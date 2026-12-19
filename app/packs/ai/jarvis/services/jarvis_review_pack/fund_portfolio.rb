# frozen_string_literal: true

# The pack for "review the portfolio of Fund II" (reviews design §3.3, rules PORT-F*). Reads, as the user and by the fund's id:
#
#   list_portfolio_holdings   every position of the fund (up to 500; "N of M" when more exist), money in the FUND's currency
#   list_valuations           the latest valuation of each held company, largest holdings first (VALUATION_CHECKS of them)
#
# A fund reports in one currency, so its holdings add up; a company's valuation is in the instrument's own currency and is never
# added to anything, only dated and (for the few named) stated with its currency. Everything the writer will say is worked out here.
class JarvisReviewPack::FundPortfolio # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::PortfolioReading

  SECTIONS = ["Holdings and value", "Concentration", "Losses and exits", "Valuations"].freeze
  # One company this big a share of the fund's fair value is a concentration to know about; this big, one to act on
  TOP_SHARE_MEDIUM = 25
  TOP_SHARE_HIGH = 40
  TOP_FIVE_SHARE = 70
  SECTOR_SHARE = 50
  # Written-off cost this share of everything invested is a high flag
  WRITE_OFF_HIGH = 10
  READ_ERROR = "The fund's holdings could not be read, so nothing about value, concentration or valuations was checked."

  # @return [Fund, nil] the fund, only when the user's scope and policy both let them see it
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    fund = number && Pundit.policy_scope(user, ::Fund).find_by(id: number)
    fund if fund && Pundit.policy(user, fund).show?
  end

  def self.subject_for(user, id)
    fund = find(user, id)
    fund && "portfolio of #{fund.name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the fund or the reading tools are not offered to them
  def build
    @fund = self.class.find(@user, @id)
    return nil unless @fund

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["list_portfolio_holdings"] && @tools["list_valuations"]

    @currency = @fund.currency
    step("Reading the fund's holdings")
    rows, total = holding_rows(query: { fund_id_eq: @fund.id })
    if rows
      analyse(rows, total)
    else
      @sheet.flag("high", SECTIONS[0], READ_ERROR, [@sheet.fact("Holdings read", 0)])
    end
    JarvisReviewPack::Pack.new(kind: "fund_portfolio", id: @fund.id, subject: "portfolio of #{@fund.name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  def analyse(rows, total)
    count = @sheet.fact("Positions in this fund", total)
    if rows.size < total
      @sheet.flag("low", SECTIONS[0], "Only #{rows.size} of #{total} positions were read; every figure below covers those #{rows.size}.",
                  [@sheet.fact("Positions read for this review", rows.size), count])
    end
    return @sheet.flag("medium", SECTIONS[0], "The fund has no portfolio positions yet.", [count]) if rows.empty?

    @held = rows.select { |r| r["status"] == "held" }
    @companies = company_table(rows)
    value_flags(rows, count)
    step("Checking concentration")
    concentration_flags
    step("Checking losses and exits")
    loss_flags(rows)
    step("Checking when each company was last valued")
    valuation_flags
  end

  # One entry per company: the rows add up because the fund has one currency
  def company_table(rows)
    rows.group_by { |r| r["portfolio_company_id"] }.map do |id, list|
      held = list.select { |r| r["status"] == "held" }
      { id: id, name: list.first["portfolio_company"].to_s, rows: list, held: held, fmv: sum(held, "fmv"), cost: sum(held, "cost_of_remaining"),
        moic: multiple(list) }
    end
  end

  # ---- Holdings and value --------------------------------------------------------------------------------------------------------

  def value_flags(rows, count)
    @held_companies = @companies.select { |c| c[:held].any? }
    @total_fmv = sum(@held, "fmv")
    @total_cost = sum(@held, "cost_of_remaining")
    companies = @sheet.fact("Companies the fund still holds", @held_companies.size)
    fmv = @sheet.fact("Fair market value of what is held", @total_fmv, unit: "currency", currency: @currency)
    cost = @sheet.fact("Cost of what is held", @total_cost, unit: "currency", currency: @currency)
    @sheet.fact("Unrealised gain on what is held", sum(@held, "unrealized_gain"), unit: "currency", currency: @currency)
    @sheet.fact("Realised gain to date", sum(rows, "realized_gain"), unit: "currency", currency: @currency)
    @sheet.fact("Positions fully exited, written off or converted", rows.size - @held.size)
    @count = count
    return unless @total_cost.positive? && @total_fmv < @total_cost

    @sheet.flag("medium", SECTIONS[0], "What the fund holds is worth #{money_text(@total_fmv, @currency)} against a cost of #{money_text(@total_cost, @currency)}, " \
                                       "across #{@held_companies.size} companies: below cost in total.", [fmv, cost, companies])
  end

  # ---- Concentration -------------------------------------------------------------------------------------------------------------

  def concentration_flags
    return unless @total_fmv.positive?

    ranked = @held_companies.sort_by { |c| -c[:fmv] }
    top = ranked.first
    top_share = percent(top[:fmv], @total_fmv)
    share_fact = @sheet.fact("#{top[:name]}: share of the fund's fair market value", top_share, unit: "percent")
    if top_share >= TOP_SHARE_MEDIUM
      @sheet.flag(top_share >= TOP_SHARE_HIGH ? "high" : "medium", SECTIONS[1],
                  "#{top[:name]} is #{top_share}% of the fund's fair market value (#{money_text(top[:fmv], @currency)}); no other company is larger.",
                  [share_fact, @sheet.fact("#{top[:name]}: fair market value", top[:fmv], unit: "currency", currency: @currency)])
    end
    top_five_flag(ranked)
    sector_flag
    currency_flag
  end

  def top_five_flag(ranked)
    return if ranked.size <= 5

    share = percent(ranked.first(5).sum { |c| c[:fmv] }, @total_fmv)
    return if share < TOP_FIVE_SHARE

    @sheet.flag("medium", SECTIONS[1], "The five largest companies are #{share}% of the fund's fair market value, out of #{ranked.size} held: #{ranked.first(5).pluck(:name).to_sentence}.",
                [@sheet.fact("Share of fair market value in the five largest companies", share, unit: "percent"), @sheet.fact("Companies the fund still holds", ranked.size)])
  end

  def sector_flag
    sectors = @held.group_by { |r| r["sector"].presence || "No sector recorded" }.transform_values { |list| sum(list, "fmv") }
    name, fmv = sectors.max_by { |_sector, value| value }
    return unless name && sectors.size > 1

    share = percent(fmv, @total_fmv)
    return if share < SECTOR_SHARE

    @sheet.flag("medium", SECTIONS[1], "#{share}% of the fund's fair market value is in one sector, #{name}.",
                [@sheet.fact("#{name}: share of the fund's fair market value", share, unit: "percent")])
  end

  # Positions whose instrument is priced in another currency than the fund reports in
  def currency_flag
    foreign = @held.select { |r| r["instrument_currency"].present? && r["instrument_currency"] != @currency }
    return if foreign.empty?

    share = percent(sum(foreign, "fmv"), @total_fmv)
    currencies = foreign.pluck("instrument_currency").uniq.sort
    @sheet.flag("low", SECTIONS[1], "#{foreign.size} of #{@held.size} held positions are priced in #{currencies.to_sentence}, not #{@currency}: #{share}% of the fund's fair market value.",
                [@sheet.fact("Held positions priced in another currency", foreign.size), @sheet.fact("Positions still held", @held.size),
                 @sheet.fact("Share of fair market value priced in another currency", share, unit: "percent")])
  end

  # ---- Losses and exits ----------------------------------------------------------------------------------------------------------

  def loss_flags(rows)
    written_off_flag(rows)
    exit_loss_flag(rows)
    below_cost_flag
    nothing_valued_flag
    converted_flag(rows)
  end

  def written_off_flag(rows)
    gone = @companies.select { |c| c[:rows].all? { |r| r["status"] == "written_off" } }
    return if gone.empty?

    invested = gone.sum { |c| sum(c[:rows], "invested") }
    share = percent(invested, sum(rows, "invested"))
    names, extra = names_text(gone.sort_by { |c| -sum(c[:rows], "invested") }.pluck(:name))
    facts = [@sheet.fact("Companies written off", gone.size), @sheet.fact("Cost written off", invested.to_f.round(2), unit: "currency", currency: @currency),
             @sheet.fact("Share of everything invested that is written off", share, unit: "percent")] + extra
    @sheet.flag(share >= WRITE_OFF_HIGH ? "high" : "medium", SECTIONS[2],
                "#{gone.size} #{'company'.pluralize(gone.size)} #{gone.size == 1 ? 'is' : 'are'} written off (nothing left, no sale proceeds): #{names}. The cost written off is " \
                "#{money_text(invested.to_f.round(2), @currency)}, #{share}% of everything the fund invested.", facts)
  end

  def exit_loss_flag(rows)
    sold_low = rows.select { |r| r["status"] == "exited" && r["realized_gain"].to_d.negative? }
    return if sold_low.empty?

    loss = sold_low.sum { |r| r["realized_gain"].to_d }.abs.to_f.round(2)
    names, extra = names_text(sold_low.sort_by { |r| r["realized_gain"].to_d }.pluck("portfolio_company").uniq)
    @sheet.flag("medium", SECTIONS[2], "#{sold_low.size} fully exited #{'position'.pluralize(sold_low.size)} sold below cost, a realised loss of #{money_text(loss, @currency)}: #{names}.",
                [@sheet.fact("Exited positions sold below cost", sold_low.size), @sheet.fact("Realised loss on exits below cost", loss, unit: "currency", currency: @currency)] + extra)
  end

  def below_cost_flag
    low = @held_companies.select { |c| c[:moic] && c[:moic] < 1 }
    return if low.empty?

    ranked = low.sort_by { |c| c[:moic] }
    facts = [@sheet.fact("Held companies valued below what was invested", low.size)]
    ranked.first(NAMED).each { |c| facts << @sheet.fact("#{c[:name]}: multiple on invested capital (MOIC)", c[:moic]) }
    names, extra = names_text(ranked.map { |c| "#{c[:name]} (#{c[:moic]}x)" })
    @sheet.flag("medium", SECTIONS[2], "#{low.size} of #{@held_companies.size} held companies #{low.size == 1 ? 'is' : 'are'} worth less than was invested: #{names}.",
                facts + extra + [@sheet.fact("Companies the fund still holds", @held_companies.size)])
  end

  # A position held at zero value is either a write-down not yet booked as one, or a missing valuation
  def nothing_valued_flag
    zero = @held.select { |r| r["fmv"].to_d.zero? && r["cost_of_remaining"].to_d.positive? }
    return if zero.empty?

    names, extra = names_text(zero.pluck("portfolio_company").uniq)
    @sheet.flag("medium", SECTIONS[2], "#{zero.size} held #{'position'.pluralize(zero.size)} carry a fair market value of zero although cost remains: #{names}.",
                [@sheet.fact("Held positions with zero fair market value", zero.size)] + extra)
  end

  def converted_flag(rows)
    converted = rows.count { |r| r["status"] == "converted" }
    return if converted.zero?

    @sheet.flag("low", SECTIONS[2], "#{converted} #{'position'.pluralize(converted)} became another instrument through a conversion; their cost and value now sit on the new instrument, so they are neither exits nor write-offs.",
                [@sheet.fact("Positions converted into another instrument", converted)])
  end

  # ---- Valuations ----------------------------------------------------------------------------------------------------------------

  Latest = Struct.new(:company, :date, :age, :value, :currency, keyword_init: true)

  def valuation_flags
    return if @held_companies.empty?

    ranked = @held_companies.sort_by { |c| -c[:fmv] }
    checked = ranked.first(VALUATION_CHECKS)
    latest = checked.map { |company| latest_valuation(company) }
    missing = latest.select { |l| l.date.nil? }
    stale = latest.select { |l| l.date && l.date < stale_cutoff }
    fact_checked = @sheet.fact("Held companies whose valuation was checked", checked.size)
    total = @sheet.fact("Companies the fund still holds", ranked.size)
    @sheet.flag("low", SECTIONS[3], "Valuation dates were checked for the #{checked.size} largest of #{ranked.size} held companies.", [fact_checked, total]) if checked.size < ranked.size
    missing_flag(missing, fact_checked)
    stale_flag(stale.sort_by(&:date), fact_checked)
  end

  # @return [Latest] the newest valuation the user can see for the company (nil date when there is none)
  def latest_valuation(company)
    rows = read("list_valuations", portfolio_company_id: company[:id], sort: "valuation_date desc", limit: 1)
    row = rows.is_a?(Array) ? rows.first : nil
    date = row && day(row["valuation_date"])
    Latest.new(company: company, date: date, age: date && (@today - date).to_i, value: row && row["per_share_value"], currency: row && row["currency"])
  end

  def missing_flag(missing, fact_checked)
    return if missing.empty?

    fmv = missing.sum { |l| l.company[:fmv] }
    share = percent(fmv, @total_fmv)
    names, extra = names_text(missing.map { |l| l.company[:name] })
    @sheet.flag("high", SECTIONS[3], "#{missing.size} held #{'company'.pluralize(missing.size)} #{missing.size == 1 ? 'has' : 'have'} no valuation on record, so their fair market value rests on the purchase price: #{names}. " \
                                     "They carry #{share}% of the fund's fair market value.",
                [@sheet.fact("Held companies with no valuation on record", missing.size), @sheet.fact("Share of fair market value with no valuation", share, unit: "percent"), fact_checked] + extra)
  end

  def stale_flag(stale, fact_checked)
    return if stale.empty?

    share = percent(stale.sum { |l| l.company[:fmv] }, @total_fmv)
    facts = [@sheet.fact("Held companies not valued in the last #{STALE_MONTHS} months", stale.size), fact_checked,
             @sheet.fact("Share of fair market value not revalued in #{STALE_MONTHS} months", share, unit: "percent")]
    stale.first(NAMED).each do |l|
      facts << @sheet.fact("#{l.company[:name]}: days since the last valuation", l.age, unit: "days")
      facts << @sheet.fact("#{l.company[:name]}: date of the last valuation", l.date.iso8601, unit: "date")
      facts << @sheet.fact("#{l.company[:name]}: last value per share (#{l.currency})", l.value.to_f, unit: "currency", currency: l.currency) if l.value
    end
    names, extra = names_text(stale.map { |l| "#{l.company[:name]} (#{l.age} days)" })
    @sheet.flag(share >= TOP_SHARE_MEDIUM ? "high" : "medium", SECTIONS[3],
                "#{stale.size} of #{@held_companies.size} held companies #{stale.size == 1 ? 'has' : 'have'} not been valued in the last #{STALE_MONTHS} months: #{names}. " \
                "Together they carry #{share}% of the fund's fair market value.", facts + extra)
  end
end
