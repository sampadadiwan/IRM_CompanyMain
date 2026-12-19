# frozen_string_literal: true

# The pack for "review Acme Robotics" (reviews design §3.2, rules PORT-C*). Reads, as the user and by the company's id:
#
#   list_portfolio_holdings   what each fund holds in the company, in each fund's own currency (never added across funds)
#   list_valuations           the valuation history, newest first: how old the latest is, and the last move of each instrument
#   list_stock_conversions    conversions of its instruments (a merger shows as a conversion into another company)
#   list_portfolio_cashflows  dividends and interest received (tag Actual) in the last 12 months, totals per currency
#   list_portfolio_kpis       the latest report: how old it is, the KPIs the firm's own rule rates red, big moves
#
# Money facts stay in the currency of the fund (holdings, income) or of the instrument (per-share valuations) they were read in.
class JarvisReviewPack::PortfolioCompany # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::PortfolioReading

  SECTIONS = ["Our position", "Valuation", "Income and conversions", "Reporting (KPIs)"].freeze
  VALUATION_ROWS = 40
  KPI_ROWS = 80
  # A mark that moved this much (percent) since the previous one is worth a question
  MOVE_PERCENT = 20
  # A report older than this (days) is overdue for a company that reports quarterly or monthly; older than a year is high
  KPI_OVERDUE_DAYS = 120
  KPI_VERY_OVERDUE_DAYS = 365
  KPI_NAMED = 8
  INCOME_MONTHS = 12
  READ_ERROR = "The company's holdings could not be read, so nothing about our position was checked."

  # @return [Investor, nil] the company, only when the user's scope and policy both let them see it
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    company = number && Pundit.policy_scope(user, ::Investor).portfolio_companies.find_by(id: number)
    company if company && Pundit.policy(user, company).show?
  end

  def self.subject_for(user, id)
    company = find(user, id)
    company && "portfolio company #{company.investor_name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the company or the reading tools are not offered to them
  def build
    @company = self.class.find(@user, @id)
    return nil unless @company

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["list_portfolio_holdings"] && @tools["list_valuations"]

    @name = @company.investor_name
    step("Reading what the funds hold")
    rows, total = holding_rows(portfolio_company_id: @company.id)
    if rows
      position_flags(rows, total)
      step("Reading the valuations")
      valuation_flags
      step("Reading income and conversions")
      income_flags
      conversion_flags
      step("Reading the latest KPIs")
      kpi_flags
    else
      @sheet.flag("high", SECTIONS[0], READ_ERROR, [@sheet.fact("Holdings read", 0)])
    end
    JarvisReviewPack::Pack.new(kind: "portfolio_company", id: @company.id, subject: "portfolio company #{@name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  # ---- Our position --------------------------------------------------------------------------------------------------------------

  def position_flags(rows, total)
    @rows = rows
    @held = rows.select { |r| r["status"] == "held" }
    count = @sheet.fact("Positions in this company", total)
    if rows.size < total
      @sheet.flag("low", SECTIONS[0], "Only #{rows.size} of #{total} positions were read; every figure below covers those #{rows.size}.",
                  [@sheet.fact("Positions read for this review", rows.size), count])
    end
    return @sheet.flag("medium", SECTIONS[0], "No fund you can see holds or has held this company.", [count]) if rows.empty?

    by_fund = rows.group_by { |r| r["fund_id"] }
    funds = @sheet.fact("Funds with a position in this company", by_fund.size)
    by_fund.each_value { |list| fund_position(list) }
    currencies = rows.pluck("currency").uniq
    if currencies.size > 1
      @sheet.flag("low", SECTIONS[0], "#{by_fund.size} funds hold this company and report in #{currencies.size} currencies (#{currencies.sort.to_sentence}), so the amounts are shown per fund and never added.",
                  [funds, @sheet.fact("Currencies the funds report in", currencies.size)])
    end
    instruments_fact
  end

  # Cost, value and multiple of one fund's position, in that fund's currency; then what is wrong with it
  def fund_position(list)
    fund = list.first["fund"].to_s
    currency = list.first["currency"]
    held = list.select { |r| r["status"] == "held" }
    cost = @sheet.fact("#{fund}: cost of what is held", sum(held, "cost_of_remaining"), unit: "currency", currency: currency)
    fmv = @sheet.fact("#{fund}: fair market value", sum(held, "fmv"), unit: "currency", currency: currency)
    moic = multiple(list)
    moic_fact = moic && @sheet.fact("#{fund}: multiple on invested capital (MOIC)", moic)
    return fund_gone(list, fund, currency) if held.empty?

    if moic && moic < 1
      @sheet.flag("medium", SECTIONS[0], "In #{fund} the holding is worth #{money_text(sum(held, 'fmv'), currency)} against a cost of #{money_text(sum(held, 'cost_of_remaining'), currency)}: " \
                                         "a multiple of #{moic}x, below what was invested.", [fmv, cost, moic_fact])
    elsif sum(held, "fmv").zero?
      @sheet.flag("medium", SECTIONS[0], "In #{fund} the holding has a fair market value of zero although cost remains.", [fmv, cost])
    end
  end

  def fund_gone(list, fund, currency)
    if list.all? { |r| r["status"] == "written_off" }
      invested = sum(list, "invested")
      @sheet.flag("high", SECTIONS[0], "#{fund} has written this company off: #{money_text(invested, currency)} invested, nothing left and no sale proceeds.",
                  [@sheet.fact("#{fund}: cost written off", invested, unit: "currency", currency: currency)])
    elsif list.any? { |r| r["status"] == "exited" } && sum(list, "realized_gain").negative?
      loss = sum(list, "realized_gain").abs
      @sheet.flag("medium", SECTIONS[0], "#{fund} has fully exited at a realised loss of #{money_text(loss, currency)}.",
                  [@sheet.fact("#{fund}: realised loss on exit", loss, unit: "currency", currency: currency)])
    end
  end

  def instruments_fact
    names = @held.pluck("instrument").compact.uniq
    @sheet.fact("Instruments still held", names.empty? ? "None" : names.join("; "), unit: "text")
  end

  # ---- Valuation -----------------------------------------------------------------------------------------------------------------

  def valuation_flags
    rows = read("list_valuations", portfolio_company_id: @company.id, sort: "valuation_date desc", limit: VALUATION_ROWS)
    return @sheet.flag("low", SECTIONS[1], "The valuations could not be read, so the age of the latest mark was not checked.", [@sheet.fact("Valuations read", 0)]) unless rows.is_a?(Array)

    dated = rows.filter_map { |r| (date = day(r["valuation_date"])) && [date, r] }.sort_by { |date, _| -date.to_time.to_i }
    return no_valuation_flag if dated.empty?

    latest_date, = dated.first
    age = (@today - latest_date).to_i
    date_fact = @sheet.fact("Date of the latest valuation", latest_date.iso8601, unit: "date")
    age_fact = @sheet.fact("Days since the latest valuation", age, unit: "days")
    if latest_date < stale_cutoff && @held.any?
      @sheet.flag("medium", SECTIONS[1], "The latest valuation is #{age} days old, older than #{STALE_MONTHS} months, while funds still hold the company.",
                  [age_fact, date_fact, @sheet.fact("Months after which a valuation counts as stale", STALE_MONTHS)])
    end
    move_flags(dated)
  end

  def no_valuation_flag
    return unless @held.any?

    @sheet.flag("high", SECTIONS[1], "No valuation is on record for this company, so what the funds hold rests on the purchase price.",
                [@sheet.fact("Valuations on record", 0), @sheet.fact("Positions still held", @held.size)])
  end

  # The last move of each instrument's mark: the newest value against the one before it (same instrument, so the same currency)
  def move_flags(dated)
    dated.group_by { |_, r| r["instrument"] }.each do |instrument, list|
      (date, now), (before_date, before) = list.first(2)
      next unless before && before["per_share_value"].to_d.positive?

      change = ((now["per_share_value"].to_d - before["per_share_value"].to_d) / before["per_share_value"].to_d * 100).round(1).to_f
      next if change.abs < MOVE_PERCENT

      move_flag(instrument.to_s, change, now, before, date, before_date)
    end
  end

  def move_flag(instrument, change, now, before, date, before_date)
    currency = now["currency"]
    facts = [@sheet.fact("#{instrument}: change in value per share since the previous valuation", change.abs, unit: "percent"),
             @sheet.fact("#{instrument}: value per share now", now["per_share_value"].to_f, unit: "currency", currency: currency),
             @sheet.fact("#{instrument}: value per share before", before["per_share_value"].to_f, unit: "currency", currency: currency),
             @sheet.fact("#{instrument}: date of the latest valuation", date.iso8601, unit: "date"),
             @sheet.fact("#{instrument}: date of the previous valuation", before_date.iso8601, unit: "date")]
    word = change.negative? ? "down" : "up"
    @sheet.flag(change.negative? ? "medium" : "low", SECTIONS[1],
                "The value per share of #{instrument} is #{word} #{change.abs}% since the previous valuation, from #{money_text(before['per_share_value'].to_f, currency)} " \
                "to #{money_text(now['per_share_value'].to_f, currency)}. Worth asking what drove the move.", facts)
  end

  # ---- Income and conversions ----------------------------------------------------------------------------------------------------

  def income_flags
    since = @today.advance(months: -INCOME_MONTHS)
    cash = read("list_portfolio_cashflows", portfolio_company_id: @company.id, tag: "Actual", from_date: since.iso8601, to_date: @today.iso8601, limit: 100)
    return unless cash.is_a?(Hash)

    totals = Array(cash["totals"]).select { |t| t["tag"] == "Actual" }
    totals.each { |t| @sheet.fact("Income received in the last #{INCOME_MONTHS} months (#{t['currency']})", t["total"].to_f, unit: "currency", currency: t["currency"]) }
    debt = @held.select { |r| r["instrument_category"].to_s.casecmp?("Debt") }
    return unless debt.any? && totals.sum { |t| t["total"].to_d }.zero?

    @sheet.flag("medium", SECTIONS[2], "#{debt.size} held debt #{'position'.pluralize(debt.size)} but no interest or dividend has been received in the last #{INCOME_MONTHS} months.",
                [@sheet.fact("Held debt positions", debt.size), @sheet.fact("Months looked back for income", INCOME_MONTHS)])
  end

  def conversion_flags
    listed = read("list_stock_conversions", portfolio_company_id: @company.id, limit: 50)
    return unless listed.is_a?(Hash) && Array(listed["rows"]).any?

    rows = listed["rows"]
    count = @sheet.fact(listed["limited"] ? "Conversions read (the list was cut)" : "Conversions of this company's instruments", rows.size)
    latest = rows.first
    date = day(latest["conversion_date"])
    facts = [count] + (date ? [@sheet.fact("Date of the latest conversion", date.iso8601, unit: "date")] : [])
    merged = rows.filter_map { |r| r["to_portfolio_company"].presence }.uniq
    text = "#{rows.size} #{'conversion'.pluralize(rows.size)} on record; the latest turned #{latest['from_instrument']} into #{latest['to_instrument']}" \
           "#{" (#{latest['from_quantity']} units became #{latest['to_quantity']})" if latest['from_quantity'] && latest['to_quantity']}."
    facts << @sheet.fact("Units converted in the latest conversion", latest["from_quantity"].to_f) if latest["from_quantity"]
    facts << @sheet.fact("Units received in the latest conversion", latest["to_quantity"].to_f) if latest["to_quantity"]
    @sheet.flag("low", SECTIONS[2], text, facts)
    return if merged.empty?

    @sheet.flag("medium", SECTIONS[2], "Part of this company moved into #{merged.to_sentence} through a conversion across companies, so its cost and value now sit under that company.",
                [count])
  end

  # ---- KPIs ----------------------------------------------------------------------------------------------------------------------

  def kpi_flags
    rows = read("list_portfolio_kpis", portfolio_company_ids: [@company.id], sort: "kpi_report_as_of desc", limit: KPI_ROWS)
    return @sheet.flag("low", SECTIONS[3], "The KPIs could not be read, so reporting was not checked.", [@sheet.fact("KPIs read", 0)]) unless rows.is_a?(Array)
    return @sheet.flag("medium", SECTIONS[3], "No KPIs are on record for this company.", [@sheet.fact("KPIs on record", 0)]) if rows.empty?

    dated = rows.filter_map { |r| (as_of = day(r["as_of"])) && [as_of, r] }
    return if dated.empty?

    latest_date = dated.map(&:first).max
    latest = dated.select { |as_of, _| as_of == latest_date }.map(&:last)
    age = (@today - latest_date).to_i
    date_fact = @sheet.fact("As-of date of the latest KPI report", latest_date.iso8601, unit: "date")
    age_fact = @sheet.fact("Days since the latest KPI report", age, unit: "days")
    overdue_flag(age, age_fact, date_fact)
    latest_facts(latest)
    red_flag(latest)
    move_kpi_flags(latest)
  end

  def overdue_flag(age, age_fact, date_fact)
    return if age <= KPI_OVERDUE_DAYS

    @sheet.flag(age > KPI_VERY_OVERDUE_DAYS ? "high" : "medium", SECTIONS[3],
                "KPI reporting is overdue: the latest report is #{age} days old.", [age_fact, date_fact, @sheet.fact("Days after which a report counts as overdue", KPI_OVERDUE_DAYS, unit: "days")])
  end

  # The latest figures as the company reported them, with their units, for the writer to quote
  def latest_facts(latest)
    latest.first(KPI_NAMED).each do |r|
      value = [r["display_value"].presence || r["value"], r["unit"].presence].compact.join(" ")
      @sheet.fact("#{r['name']} (#{r['period']}, latest report)", value, unit: "text")
    end
  end

  def red_flag(latest)
    red = latest.select { |r| r["rag_status"].to_s.casecmp?("red") }
    return if red.empty?

    facts = [@sheet.fact("KPIs the firm's own rule rates red", red.size), @sheet.fact("KPIs in the latest report", latest.size)]
    names, extra = names_text(red.pluck("name").uniq)
    @sheet.flag("medium", SECTIONS[3], "#{red.size} of #{latest.size} KPIs in the latest report are rated red: #{names}.", facts + extra)
  end

  # A move against the metric's own direction (the firm's rule says which way is better), by a fifth or more
  def move_kpi_flags(latest)
    latest.each do |r|
      change = r["percentage_change"].to_s.delete("%").to_d
      worse = (r["rag_direction"] == "higher_is_better" && change <= -MOVE_PERCENT) || (r["rag_direction"] == "lower_is_better" && change >= MOVE_PERCENT)
      next unless worse

      @sheet.flag("medium", SECTIONS[3], "#{r['name']} moved the wrong way: #{change.negative? ? 'down' : 'up'} #{change.abs.to_f}% on the previous period.",
                  [@sheet.fact("#{r['name']}: change on the previous period", change.abs.to_f, unit: "percent")])
    end
  end
end
