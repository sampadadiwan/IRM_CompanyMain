# frozen_string_literal: true

# The pack for "review the portfolio of Fund II" (reviews design §3.3, rules PORT-F*). Reads, as the user and by the fund's id:
#
#   list_portfolio_holdings    positions of the fund, money in the FUND's currency. Totals, counts and sums come from SQL aggregates
#                              over the whole fund; only the named lists are capped (largest first) and say "N of M"
#   list_portfolio_investments the fund's purchases still held: which valuation priced each one (valuation_id), its date and source
#
# A fund reports in one currency, so its holdings add up. Shares are shares of the PORTFOLIO's fair market value (what is held), not of
# NAV: cash, receivables and fees are not in the denominator. Everything the writer will say is worked out here.
class JarvisReviewPack::FundPortfolio # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::PortfolioReading

  SECTIONS = ["Holdings and value", "Concentration", "Losses and exits", "Valuations"].freeze
  # One company this big a share of the portfolio's fair value is a concentration to know about; this big, one to act on
  TOP_SHARE_MEDIUM = 25
  TOP_SHARE_HIGH = 40
  TOP_FIVE_SHARE = 70
  SECTOR_SHARE = 50
  # Stale marks carrying this share of the portfolio's fair value are a high flag
  STALE_SHARE_HIGH = 25
  # Written-off cost this share of everything invested is a high flag
  WRITE_OFF_HIGH = 10
  # SEBI AIF Regulations 15(1)(c): the most one investee may take of investable funds, by category
  SEBI_INVESTEE_LIMIT = { "Category I" => 25, "Category II" => 25, "Category III" => 10 }.freeze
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
    return nil unless @tools["list_portfolio_holdings"]

    @currency = @fund.currency
    step("Reading the fund's holdings")
    analyse
    JarvisReviewPack::Pack.new(kind: "fund_portfolio", id: @fund.id, subject: "portfolio of #{@fund.name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  # ---- Reads -----------------------------------------------------------------------------------------------------------------------

  def holdings(scope: nil, query: {}, **rest)
    args = { scope: scope, query: { fund_id_eq: @fund.id }.merge(query) }.compact
    read("list_portfolio_holdings", **args, **rest)
  end

  # @return [Integer, nil] nil when the read failed (never read as zero)
  def holding_count(scope: nil, query: {})
    result = holdings(scope: scope, query: query, aggregate: "count")
    result.is_a?(Hash) && result["count"] ? result["count"].to_i : nil
  end

  # @return [Float, nil] a SQL sum in the fund's currency; nil when the read failed
  def holding_sum(field, scope: nil, query: {})
    result = holdings(scope: scope, query: query, aggregate: "sum", aggregate_field: field)
    result.is_a?(Hash) && result["total"] ? result["total"].to_d.to_f.round(2) : nil
  end

  # @return [Array<Hash>, nil] up to LIST_LIMIT rows, in the order asked for; nil when the read failed
  def holding_list(sort:, scope: nil, query: {})
    result = holdings(scope: scope, query: query, sort: sort, limit: LIST_LIMIT)
    result.is_a?(Array) ? result : nil
  end

  # ---- Flow ------------------------------------------------------------------------------------------------------------------------

  def analyse
    positions = holding_count
    return @sheet.flag("medium", SECTIONS[0], READ_ERROR, [@sheet.fact("Holdings read", 0)]) unless positions

    count = @sheet.fact("Positions in this fund", positions)
    return @sheet.flag("medium", SECTIONS[0], "The fund has no portfolio positions yet.", [count]) if positions.zero?

    @held_count = holding_count(scope: "held")
    @held = holding_list(sort: "fmv desc", scope: "held")
    @total_fmv = holding_sum("fmv", scope: "held")
    @total_cost = holding_sum("cost_of_remaining", scope: "held")
    return @sheet.flag("medium", SECTIONS[0], READ_ERROR, [@sheet.fact("Holdings read", 0)]) unless @held_count && @held && @total_fmv && @total_cost

    @companies = company_table(@held)
    cap_flag
    value_flags
    @feeder = @fund.master_fund_id.present? && @companies.size <= 1
    load_marks
    step("Checking concentration")
    concentration_flags
    step("Checking losses and exits")
    loss_flags
    step("Checking when each company was last valued")
    valuation_flags
  end

  # One entry per held company: the rows add up because the fund has one currency
  def company_table(rows)
    rows.group_by { |r| r["portfolio_company_id"] }.map do |id, list|
      { id: id, name: list.first["portfolio_company"].to_s, rows: list, fmv: sum(list, "fmv"), cost: sum(list, "cost_of_remaining") }
    end
  end

  # The held list is the largest positions by fair market value; the totals do not depend on it
  def cap_flag
    return if @held.size >= @held_count

    @sheet.flag("low", SECTIONS[0], "Only the #{@held.size} largest of #{@held_count} held positions were listed (largest by fair market value). Totals and shares use all #{@held_count}; " \
                                    "the five-largest, sector and per-company checks cover the #{@held.size} listed.",
                [@sheet.fact("Held positions listed for this review", @held.size), @sheet.fact("Positions still held", @held_count)])
  end

  # ---- Holdings and value --------------------------------------------------------------------------------------------------------

  def value_flags
    held_companies = @sheet.fact("Companies the fund still holds", @companies.size)
    fmv = @sheet.fact("Fair market value of what is held", @total_fmv, unit: "currency", currency: @currency)
    cost = @sheet.fact("Cost of what is held", @total_cost, unit: "currency", currency: @currency)
    held = @sheet.fact("Positions still held", @held_count)
    unrealised = holding_sum("unrealized_gain", scope: "held")
    @sheet.fact("Unrealised gain on what is held", unrealised, unit: "currency", currency: @currency) if unrealised
    realised = holding_sum("gain")
    @sheet.fact("Realised gain to date", realised, unit: "currency", currency: @currency) if realised
    @gone_count = %w[exited written_off converted].sum { |scope| holding_count(scope: scope).to_i }
    @sheet.fact("Positions fully exited, written off or converted", @gone_count)
    return unless @total_cost.positive? && @total_fmv < @total_cost

    @sheet.flag("medium", SECTIONS[0], "What the fund holds is worth #{money_text(@total_fmv, @currency)} against a cost of #{money_text(@total_cost, @currency)}, " \
                                       "across #{@held_count} positions: below cost in total.", [fmv, cost, held, held_companies])
  end

  # ---- Concentration -------------------------------------------------------------------------------------------------------------

  def concentration_flags
    return feeder_flag if @feeder
    return unless @total_fmv.positive?

    ranked = @companies.sort_by { |c| -c[:fmv] }
    top = ranked.first
    top_share = percent(top[:fmv], @total_fmv)
    share_fact = @sheet.fact("#{top[:name]}: share of the portfolio's fair market value", top_share, unit: "percent")
    if top_share >= TOP_SHARE_MEDIUM
      @sheet.flag(top_share >= TOP_SHARE_HIGH ? "high" : "medium", SECTIONS[1],
                  "#{top[:name]} is #{top_share}% of the portfolio's fair market value (#{money_text(top[:fmv], @currency)}); " \
                  "that is a share of what the fund holds, not of its net asset value, and no other company is larger.",
                  [share_fact, @sheet.fact("#{top[:name]}: fair market value", top[:fmv], unit: "currency", currency: @currency)])
    end
    top_five_flag(ranked)
    investee_limit_flag(ranked)
    sector_flags
    currency_flag
  end

  # A feeder whose only holding is its master has a "100% in one company" that says nothing; the master is the fund to review
  def feeder_flag
    master = @fund.master_fund&.name
    @sheet.flag("low", SECTIONS[1], "This is a feeder fund holding #{@companies.size == 1 ? 'one position' : 'no positions'}#{" through #{master}" if master}, so concentration, " \
                                    "sector and currency shares were not checked; review the master fund's portfolio instead.",
                [@sheet.fact("Companies the fund still holds", @companies.size)])
  end

  def top_five_flag(ranked)
    return if ranked.size <= 5

    share = percent(ranked.first(5).sum { |c| c[:fmv] }, @total_fmv)
    return if share < TOP_FIVE_SHARE

    @sheet.flag("medium", SECTIONS[1], "The five largest companies are #{share}% of the portfolio's fair market value: #{ranked.first(5).pluck(:name).to_sentence}.",
                [@sheet.fact("Share of the portfolio's fair market value in the five largest companies", share, unit: "percent")])
  end

  # SEBI AIF Regulations 15(1)(c) caps one investee at a share of INVESTABLE funds, by category. The fund's committed capital is the
  # nearest figure the app holds, so this is a screen (a cost share of commitments), not the regulatory test, and says so.
  def investee_limit_flag(ranked)
    limit = SEBI_INVESTEE_LIMIT[@fund.category.to_s.strip]
    committed = @fund.committed_amount_cents.to_d / 100
    return unless limit && committed.positive?

    over = ranked.map { |c| [c, percent(c[:cost], committed)] }.select { |_, share| share >= limit }.sort_by { |_, share| -share }
    return if over.empty?

    company, share = over.first
    more = over.size - 1
    text = "#{company[:name]} cost #{money_text(company[:cost], @currency)}, #{share}% of the fund's committed capital; #{@fund.category} funds may put at most #{limit}% " \
           "of investable funds in one investee (SEBI AIF Regulations). This is a screen on cost against commitments, not the regulatory test, which is on investable funds."
    text += " #{more} #{'other company'.pluralize(more)} #{more == 1 ? 'is' : 'are'} also over." if more.positive?
    facts = [@sheet.fact("#{company[:name]}: cost of what is held", company[:cost], unit: "currency", currency: @currency),
             @sheet.fact("#{company[:name]}: cost as a share of committed capital", share, unit: "percent"),
             @sheet.fact("SEBI investee limit for #{@fund.category}", limit, unit: "percent")]
    facts << @sheet.fact("Other companies over the investee limit", more) if more.positive?
    @sheet.flag("medium", SECTIONS[1], text, facts)
  end

  # Sector concentration among the companies that have a sector; positions without one are a data gap, not a sector
  def sector_flags
    tagged, untagged = @held.partition { |r| r["sector"].present? }
    gap = percent(sum(untagged, "fmv"), @total_fmv)
    if gap >= SECTOR_SHARE
      @sheet.flag("low", SECTIONS[1], "#{gap}% of the portfolio's fair market value has no sector recorded, so sector concentration could not be checked.",
                  [@sheet.fact("Share of the portfolio's fair market value with no sector recorded", gap, unit: "percent")])
    end
    sectors = tagged.group_by { |r| r["sector"] }.transform_values { |list| sum(list, "fmv") }
    name, fmv = sectors.max_by { |_sector, value| value }
    return unless name && sectors.size > 1

    share = percent(fmv, @total_fmv)
    return if share < SECTOR_SHARE

    @sheet.flag("medium", SECTIONS[1], "#{share}% of the portfolio's fair market value is in one sector, #{name}.",
                [@sheet.fact("#{name}: share of the portfolio's fair market value", share, unit: "percent")])
  end

  # Positions whose instrument is priced in another currency than the fund reports in
  def currency_flag
    foreign = @held.select { |r| r["instrument_currency"].present? && r["instrument_currency"] != @currency }
    return if foreign.empty?

    share = percent(sum(foreign, "fmv"), @total_fmv)
    currencies = foreign.pluck("instrument_currency").uniq.sort
    @sheet.flag("low", SECTIONS[1], "#{foreign.size} of #{@held.size} listed held positions are priced in #{currencies.to_sentence}, not #{@currency}: #{share}% of the portfolio's fair market value.",
                [@sheet.fact("Held positions priced in another currency", foreign.size), @sheet.fact("Held positions listed", @held.size),
                 @sheet.fact("Share of fair market value priced in another currency", share, unit: "percent")])
  end

  # ---- Losses and exits ----------------------------------------------------------------------------------------------------------

  def loss_flags
    written_off_flag
    sale_loss_flag
    below_cost_flag
    zero_fmv_flags
    converted_flag
  end

  # Position by position: a written-off CCPS counts although the same company's equity is still held
  def written_off_flag
    count = holding_count(scope: "written_off")
    return if count.nil? || count.zero?

    rows = holding_list(sort: "bought_amount desc", scope: "written_off")
    cost = holding_sum("bought_amount", scope: "written_off")
    bought = holding_sum("bought_amount")
    transferred = holding_sum("transfer_amount")
    return unless rows && cost && bought && transferred

    invested = bought + transferred

    share = percent(cost, invested)
    companies = rows.pluck("portfolio_company").uniq
    names, extra = names_text(rows.sort_by { |r| -r["invested"].to_d }.pluck("portfolio_company").uniq)
    facts = [@sheet.fact("Positions written off", count), @sheet.fact("Cost written off", cost, unit: "currency", currency: @currency),
             @sheet.fact("Share of everything invested that is written off", share, unit: "percent")] + extra
    facts << @sheet.fact("Companies with a position written off", companies.size) if count == rows.size
    @sheet.flag(share >= WRITE_OFF_HIGH ? "high" : "medium", SECTIONS[2],
                "#{count} #{'position'.pluralize(count)} #{count == 1 ? 'is' : 'are'} written off (nothing left, no sale proceeds): #{names}. The cost written off is " \
                "#{money_text(cost, @currency)}, #{share}% of everything the fund invested.", facts)
  end

  # Sales below cost: fully exited positions and part-sales of positions still held
  def sale_loss_flag
    parts = %w[exited held].filter_map do |scope|
      query = { gain_lt: 0 }
      rows = holding_list(sort: "gain asc", scope: scope, query: query)
      count = holding_count(scope: scope, query: query)
      loss = holding_sum("gain", scope: scope, query: query)
      [rows, count, loss] if rows && count&.positive? && loss
    end
    return if parts.empty?

    count = parts.sum { |_, n, _| n }
    loss = parts.sum { |_, _, amount| amount.abs }.round(2)
    rows = parts.flat_map(&:first).sort_by { |r| r["realized_gain"].to_d }
    names, extra = names_text(rows.pluck("portfolio_company").uniq)
    @sheet.flag("medium", SECTIONS[2], "#{count} #{'position'.pluralize(count)} sold below cost (full exits and part-sales), a realised loss of #{money_text(loss, @currency)}: #{names}.",
                [@sheet.fact("Positions sold below cost", count), @sheet.fact("Realised loss on sales below cost", loss, unit: "currency", currency: @currency)] + extra)
  end

  # Valued companies worth less than the cost of what is still held (a company with no value at all is the zero-value flag, not this one)
  def below_cost_flag
    low = @companies.select { |c| c[:fmv].positive? && c[:cost].positive? && c[:fmv] < c[:cost] }
    return if low.empty?

    ratio = ->(c) { (c[:fmv] / c[:cost]).round(2).to_f }
    ranked = low.sort_by { |c| ratio.call(c) }
    facts = [@sheet.fact("Held companies valued below the cost of what is held", low.size)]
    ranked.first(NAMED).each { |c| facts << @sheet.fact("#{c[:name]}: value as a multiple of the cost of what is held", ratio.call(c)) }
    names, extra = names_text(ranked.map { |c| "#{c[:name]} (#{ratio.call(c)}x)" })
    @sheet.flag("medium", SECTIONS[2], "#{low.size} of #{@companies.size} held companies #{low.size == 1 ? 'is' : 'are'} worth less than the cost of what the fund still holds: #{names}.",
                facts + extra + [@sheet.fact("Companies the fund still holds", @companies.size)])
  end

  # Held at zero although cost remains. With no valuation on record the company is carried at zero (one flag, ranked by cost);
  # with a valuation it is a write-down to zero not yet booked as a write-off.
  def zero_fmv_flags
    query = { fmv_eq: 0 }
    rows = holding_list(sort: "cost_of_remaining desc", scope: "held", query: query)
    return unless rows

    zero = rows.select { |r| r["cost_of_remaining"].to_d.positive? }
    return if zero.empty?

    unvalued, valued = zero.partition { |r| unvalued?(r) }
    unvalued_flag(unvalued)
    return if valued.empty?

    names, extra = names_text(valued.sort_by { |r| -r["cost_of_remaining"].to_d }.pluck("portfolio_company").uniq)
    @sheet.flag("medium", SECTIONS[2], "#{valued.size} held #{'position'.pluralize(valued.size)} carry a fair market value of zero although cost remains: #{names}.",
                [@sheet.fact("Held positions with zero fair market value", valued.size)] + extra)
  end

  def unvalued_flag(rows)
    return if rows.empty?

    by_company = rows.group_by { |r| r["portfolio_company"] }.transform_values { |list| sum(list, "cost_of_remaining") }
    cost = by_company.values.sum.round(2)
    share = percent(cost, @total_cost)
    names, extra = names_text(by_company.sort_by { |_, value| -value }.map(&:first))
    @sheet.flag("high", SECTIONS[3], "#{by_company.size} held #{'company'.pluralize(by_company.size)} #{by_company.size == 1 ? 'has' : 'have'} no valuation on record, so #{by_company.size == 1 ? 'it is' : 'they are'} carried at zero: #{names}. " \
                                     "Together they cost #{money_text(cost, @currency)}, #{share}% of the cost of what the fund holds.",
                [@sheet.fact("Held companies carried at zero for want of a valuation", by_company.size), @sheet.fact("Cost of companies with no valuation", cost, unit: "currency", currency: @currency),
                 @sheet.fact("Share of the cost of what is held with no valuation", share, unit: "percent")] + extra)
  end

  def converted_flag
    converted = holding_count(scope: "converted").to_i
    return if converted.zero?

    @sheet.flag("low", SECTIONS[2], "#{converted} #{'position'.pluralize(converted)} became another instrument through a conversion; their cost and value now sit on the new instrument, so they are neither exits nor write-offs.",
                [@sheet.fact("Positions converted into another instrument", converted)])
  end

  # ---- Valuations ----------------------------------------------------------------------------------------------------------------

  Mark = Struct.new(:date, :source, :valued, keyword_init: true)

  # What priced each held position: the valuation the holding itself recorded (valuation_id), per company and instrument
  # (not "the newest mark of the company on any instrument or source")
  def load_marks
    @marks = nil
    return unless @tools["list_portfolio_investments"]

    query = { fund_id_eq: @fund.id, net_quantity_gt: 0 }
    total = read("list_portfolio_investments", query: query, aggregate: "count")
    rows = read("list_portfolio_investments", query: query, limit: LIST_LIMIT)
    return unless rows.is_a?(Array) && total.is_a?(Hash) && total["count"]

    @marks_listed = rows.size
    @marks_total = total["count"].to_i
    buys = rows.select { |r| r["buy"] && r["net_quantity"].to_d.positive? }
    @marks = buys.group_by { |r| [r["portfolio_company_id"], r["instrument"]] }.transform_values do |list|
      dated = list.filter_map { |r| (date = day(r["valuation_date"])) && [date, r["valuation_source"]] }
      newest = dated.max_by(&:first)
      Mark.new(date: newest&.first, source: newest&.last, valued: list.any? { |r| r["valuation_id"].present? })
    end
  end

  # Only on the evidence of the holding's own purchases: no evidence means we do not claim "no valuation"
  def unvalued?(row)
    mark = @marks && @marks[[row["portfolio_company_id"], row["instrument"]]]
    mark ? !mark.valued : false
  end

  def valuation_flags
    return if @feeder || @held.empty?

    return @sheet.flag("low", SECTIONS[3], "How recently each holding was valued could not be read, so valuation dates were not checked.", [@sheet.fact("Valuation dates read", 0)]) unless @marks

    listed = @sheet.fact("Purchases still held whose valuation was checked", @marks_listed)
    @sheet.flag("low", SECTIONS[3], "Valuation dates were checked for #{@marks_listed} of #{@marks_total} purchases still held.", [listed, @sheet.fact("Purchases still held", @marks_total)]) if @marks_listed < @marks_total
    stale_flag(stale_companies, listed)
  end

  # The oldest mark among a company's held instruments governs it: a fresh mark on one instrument does not hide a stale one on another
  def stale_companies
    by_id = @companies.index_by { |c| c[:id] }
    @marks.select { |_, m| m.valued && m.date && m.date < stale_cutoff }.filter_map do |(company_id, instrument), mark|
      company = by_id[company_id]
      company && { company: company, instrument: instrument, mark: mark, age: (@today - mark.date).to_i }
    end.group_by { |s| s[:company][:id] }.values.map { |list| list.max_by { |s| s[:age] } }.sort_by { |s| -s[:age] }
  end

  def stale_flag(stale, listed)
    return if stale.empty?

    share = percent(stale.sum { |s| s[:company][:fmv] }, @total_fmv)
    facts = [@sheet.fact("Held companies whose pricing valuation is over #{STALE_MONTHS} months old", stale.size), listed,
             @sheet.fact("Share of the portfolio's fair market value not revalued in #{STALE_MONTHS} months", share, unit: "percent")]
    stale.first(NAMED).each do |s|
      name = s[:company][:name]
      facts << @sheet.fact("#{name}: days since the valuation that prices the holding", s[:age], unit: "days")
      facts << @sheet.fact("#{name}: date of the valuation that prices the holding", s[:mark].date.iso8601, unit: "date")
      facts << @sheet.fact("#{name}: source of that valuation", s[:mark].source.to_s.presence || "unknown", unit: "text")
    end
    names, extra = names_text(stale.map { |s| "#{s[:company][:name]} (#{s[:age]} days, #{s[:instrument]})" })
    @sheet.flag(share >= STALE_SHARE_HIGH ? "high" : "medium", SECTIONS[3],
                "#{stale.size} of #{@companies.size} held companies #{stale.size == 1 ? 'is' : 'are'} priced by a valuation older than #{STALE_MONTHS} months: #{names}. " \
                "Together they carry #{share}% of the portfolio's fair market value.", facts + extra)
  end
end
