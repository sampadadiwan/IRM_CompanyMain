# frozen_string_literal: true

# The pack for "review Acme Robotics" (reviews design §3.2, rules PORT-C*). Reads, as the user and by the company's id:
#
#   list_portfolio_holdings   what each fund holds in the company, in each fund's own currency (never added across funds)
#   list_portfolio_investments the purchases still held and the valuation (valuation_id, date, source) that priced each one
#   list_valuations           the valuation history, newest first: the last move of each instrument within one source
#   list_stock_conversions    conversions of its instruments (a merger shows as a conversion into another company)
#   list_portfolio_cashflows  dividends and interest received (tag Actual) in the last 12 months, totals per currency
#   list_portfolio_kpis       the latest report: how old it is, the KPIs the firm's own rule rates red, big moves
#
# Money facts stay in the currency of the fund (holdings, income) or of the instrument (per-share valuations) they were read in.
class JarvisReviewPack::PortfolioCompany # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable
  include JarvisReviewPack::PortfolioReading
  include JarvisReviewPack::PortfolioCompanyKpis

  SECTIONS = ["Our position", "Valuation", "Income and conversions", "Reporting (KPIs)"].freeze
  VALUATION_ROWS = 40
  KPI_ROWS = 80
  # A mark that moved this much (percent) since the previous one is worth a question
  MOVE_PERCENT = 20
  # A report older than this (days) is overdue for a company that reports quarterly or monthly; older than a year is high
  KPI_OVERDUE_DAYS = 120
  # A report overdue by how often the company reports (the latest report's period); a monthly reporter 100 days late is not on time
  KPI_OVERDUE_BY_PERIOD = { "Month" => 45, "Quarter" => 120, "Half Year" => 210, "Year" => 400, "YTD" => 120 }.freeze
  # Convertible paper pays nothing in cash until it converts or matures, so "no income" is not a finding for it
  NO_CURRENT_COUPON = /convertible|ccd|ocd|ccps|ocps/i
  # Now setting(:kpi_very_overdue_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  KPI_NAMED = 8
  INCOME_MONTHS = 12
  READ_ERROR = "The company's holdings could not be read, so nothing about our position was checked."
  # For each kind of finding: [kind, who acts, buttons]. kind says where the card puts it (issue "Needs you", good "Going well", data "Data
  # issues", info folded; nil = by severity); a missing KPI report is the company's to fix, a stale valuation the fund's. The key before ":"
  # is the problem type, and the full key (with the KPI name) lets the next review say what is new or gone.
  FLAG_META = {
    "read_failed" => ["issue", "fund", [:company]], "positions_cut" => ["data", "fund", []], "no_holder" => ["issue", "fund", []],
    "multi_currency" => ["info", "fund", []], "below_cost" => ["issue", "fund", [:company]], "fmv_zero" => ["issue", "fund", [:company]],
    "position" => ["info", "fund", []], "written_off" => ["issue", "fund", [:company]], "exit_loss" => ["issue", "fund", []],
    "valuations_unread" => ["data", "fund", []], "marks_unread" => ["data", "fund", []], "no_valuation" => ["data", "fund", [:company]],
    "valuation_stale" => ["data", "fund", [:company]], "valuation_up" => ["good", "fund", []], "valuation_down" => ["issue", "fund", [:company]],
    "no_income" => ["issue", "fund", [:company]], "conversion" => ["info", "fund", []], "company_moved" => ["issue", "fund", [:company]],
    "kpi_unavailable" => ["data", "fund", []], "kpi_unread" => ["data", "fund", []], "kpi_missing" => ["data", "company", [:kpis]],
    "kpi_overdue" => ["data", "company", [:kpis]], "kpi_red" => ["issue", "company", [:kpis]], "kpi_move" => [nil, "company", [:kpis]],
    "kpi_improved" => ["good", "company", []], "kpi_unit_doubtful" => ["data", "company", [:kpis]], "valuation_vs_kpi" => ["issue", "fund", [:company]],
    "valuation_with_kpi" => ["info", "fund", []]
  }.freeze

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
      valuation_cross_checks
    else
      flag_for("read_failed", "high", SECTIONS[0], READ_ERROR, [@sheet.fact("Holdings read", 0)])
    end
    build_layout(rows)
    JarvisReviewPack::Pack.new(kind: "portfolio_company", id: @company.id, subject: "portfolio company #{@name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  # Every finding goes through here so it carries where it shows, who acts and its buttons (see FLAG_META)
  def flag_for(key, severity, section, text, fact_ids)
    kind, who, buttons = FLAG_META.fetch(key.split(":").first)
    @sheet.flag(severity, section, text, fact_ids, kind: kind, who: who, actions: buttons.map { |b| company_button(b) }, key: key)
  end

  def company_button(name)
    return ["Open company", "/investors/#{@company.id}"] if name == :company

    ["KPI reports", "/kpi_reports?portfolio_company_id=#{@company.id}"]
  end

  # ---- The layout (owner, Dec 19, 2026): verdict, key numbers, our position, KPIs, trends. Every figure is worked out here in Ruby ----

  def build_layout(rows)
    layout = @sheet.layout
    return layout.verdict("#{@name}: the holdings could not be read, so nothing about our position was checked.", tone: "bad") unless rows

    layout.verdict(layout_verdict, tone: layout_tone)
    position_tiles
    kpi_tiles
    position_table
    kpi_table
    kpi_trends
  end

  def layout_issues(kind) = @sheet.ordered_flags.select { |f| f[:kind] == kind }

  def layout_tone
    issues = layout_issues("issue")
    return "bad" if issues.any? { |f| f[:severity] == "high" }

    issues.empty? && layout_issues("data").empty? ? "good" : "warn"
  end

  # One plain sentence: what we hold it at, then how many things need the fund and how many are gaps in the data
  def layout_verdict
    moic = single_currency? && @held.any? ? multiple(@held) : nil
    parts = [moic ? "held at #{JarvisReviewFormat.multiple(moic)} its cost" : "position read"]
    needs = layout_issues("issue").size
    gaps = layout_issues("data").size
    parts << (needs.zero? ? "nothing needs you" : "#{needs} #{'thing'.pluralize(needs)} to look at")
    parts << "#{gaps} data #{'gap'.pluralize(gaps)}" if gaps.positive?
    "#{@name}: #{parts.join('; ')}."
  end

  # Amounts are never added across currencies, so the headline money tiles only exist for a single-currency holding
  def single_currency? = @held.pluck("currency").uniq.size <= 1

  def position_tiles
    return if @held.empty?

    layout = @sheet.layout
    if single_currency?
      currency = @held.first["currency"]
      cost = sum(@held, "cost_of_remaining")
      fmv = sum(@held, "fmv")
      layout.tile("Invested (cost)", JarvisReviewFormat.money(cost, currency), sub: "of what is held")
      layout.tile("Fair value", JarvisReviewFormat.money(fmv, currency), sub: valuation_age_text)
      moic = multiple(@held)
      layout.tile("MOIC", JarvisReviewFormat.multiple(moic), tone: moic && moic < 1 ? "bad" : "neutral") if moic
    else
      layout.tile("Funds holding", @held.pluck("fund").uniq.size.to_s, sub: "several currencies, shown per fund")
    end
  end

  def valuation_date = Array(@marks).filter_map { |m| m[:date] }.max

  def valuation_age_text
    date = valuation_date
    date ? "valued #{JarvisReviewFormat.date(date)}" : nil
  end

  def position_table
    return if @rows.empty?

    lines = @rows.group_by { |r| r["fund"] }.map { |fund, list| position_row(fund, list) }
    @sheet.layout.table("Our position", ["Fund", { label: "Units", num: true }, { label: "Cost", num: true }, { label: "Fair value", num: true },
                                         { label: "Multiple", num: true }, "Comment"], lines)
  end

  def position_row(fund, list)
    held = list.select { |r| r["status"] == "held" }
    currency = list.first["currency"]
    moic = held.any? ? multiple(list) : nil
    comment = held.empty? ? list.pluck("status").uniq.join(", ").humanize : ("Valued at zero" if sum(held, "fmv").zero?)
    { cells: [fund, JarvisReviewFormat.count(held.sum { |r| r["quantity"].to_d }), JarvisReviewFormat.money(sum(held, "cost_of_remaining"), currency),
              JarvisReviewFormat.money(sum(held, "fmv"), currency), moic ? JarvisReviewFormat.multiple(moic) : "–", comment.to_s],
      tone: (moic && moic < 1) || (held.any? && sum(held, "fmv").zero?) ? "bad" : nil }.compact
  end

  # ---- Our position --------------------------------------------------------------------------------------------------------------

  def position_flags(rows, total)
    @rows = rows
    @held = rows.select { |r| r["status"] == "held" }
    load_marks
    count = @sheet.fact("Positions in this company", total)
    if rows.size < total
      flag_for("positions_cut", "low", SECTIONS[0], "Only #{rows.size} of #{total} positions were read; every figure below covers those #{rows.size}.",
               [@sheet.fact("Positions read for this review", rows.size), count])
    end
    return flag_for("no_holder", "medium", SECTIONS[0], "No fund you can see holds or has held this company.", [count]) if rows.empty?

    by_fund = rows.group_by { |r| r["fund_id"] }
    funds = @sheet.fact("Funds with a position in this company", by_fund.size)
    by_fund.each_value { |list| fund_position(list) }
    currencies = rows.pluck("currency").uniq
    if currencies.size > 1
      flag_for("multi_currency", "low", SECTIONS[0], "#{by_fund.size} funds hold this company and report in #{currencies.size} currencies (#{currencies.sort.to_sentence}), so the amounts are shown per fund and never added.",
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

    # No valuation at all is one finding (carried at zero, Valuation section), not a second and third here
    return if sum(held, "fmv").zero? && @marks&.any? { |m| m[:fund] == fund && !m[:valued] }

    position_flag(list, held, fund, currency, [cost, fmv, moic_fact])
    if moic && moic < 1
      flag_for("below_cost", "medium", SECTIONS[0], "In #{fund} the holding is worth #{money_text(sum(held, 'fmv'), currency)} against a cost of #{money_text(sum(held, 'cost_of_remaining'), currency)}: " \
                                                    "a multiple of #{moic}x, below what was invested.", [fmv, cost, moic_fact])
    elsif sum(held, "fmv").zero?
      flag_for("fmv_zero", "medium", SECTIONS[0], "In #{fund} the holding has a fair market value of zero although cost remains.", [fmv, cost])
    end
  end

  # What the fund holds, plainly: units, cost, fair value and its date, multiple, unrealised and realised gain, all in the fund's currency
  def position_flag(list, held, fund, currency, fact_ids)
    instruments = held.pluck("instrument").compact.uniq
    units = held.sum { |r| r["quantity"].to_d }
    marked = Array(@marks).select { |m| m[:fund] == fund && m[:date] }.pluck(:date).min
    cost = sum(held, "cost_of_remaining")
    text = "#{fund} holds #{instruments.to_sentence}#{" (#{grouped_number(units)} units)" if units.positive?}: cost of what is held #{money_text(cost, currency)}, " \
           "fair value #{money_text(sum(held, 'fmv'), currency)}#{" (as of #{I18n.l(marked, format: :long)})" if marked}"
    moic = multiple(list)
    text << ", multiple #{moic}x" if moic
    text << ", unrealised gain #{gain_text(sum(held, 'unrealized_gain'), currency)}; realised so far #{gain_text(sum(list, 'realized_gain'), currency)}."
    facts = fact_ids.compact + [@sheet.fact("#{fund}: unrealised gain", sum(held, "unrealized_gain").abs, unit: "currency", currency: currency),
                                @sheet.fact("#{fund}: realised so far", sum(list, "realized_gain").abs, unit: "currency", currency: currency)]
    facts << @sheet.fact("#{fund}: units held", units.to_f, unit: "count") if units.positive?
    facts << @sheet.fact("#{fund}: date of the valuation behind the fair value", marked.iso8601, unit: "date") if marked
    flag_for("position", "info", SECTIONS[0], text, facts)
  end

  # A gain is shown as an amount; a loss is spelled "a loss of", since the checker never backs a negative figure with its magnitude
  def gain_text(value, currency) = value.negative? ? "a loss of #{money_text(value.abs, currency)}" : money_text(value, currency)

  def fund_gone(list, fund, currency)
    if list.all? { |r| r["status"] == "written_off" }
      invested = sum(list, "invested")
      flag_for("written_off", "high", SECTIONS[0], "#{fund} has written this company off: #{money_text(invested, currency)} invested, nothing left and no sale proceeds.",
               [@sheet.fact("#{fund}: cost written off", invested, unit: "currency", currency: currency)])
    elsif list.any? { |r| r["status"] == "exited" } && sum(list, "realized_gain").negative?
      loss = sum(list, "realized_gain").abs
      flag_for("exit_loss", "medium", SECTIONS[0], "#{fund} has fully exited at a realised loss of #{money_text(loss, currency)}.",
               [@sheet.fact("#{fund}: realised loss on exit", loss, unit: "currency", currency: currency)])
    end
  end

  def instruments_fact
    names = @held.pluck("instrument").compact.uniq
    @sheet.fact("Instruments still held", names.empty? ? "None" : names.join("; "), unit: "text")
  end

  # ---- Valuation -----------------------------------------------------------------------------------------------------------------

  def valuation_flags
    held_marks_flags
    rows = read("list_valuations", portfolio_company_id: @company.id, sort: "valuation_date desc", limit: VALUATION_ROWS)
    return flag_for("valuations_unread", "low", SECTIONS[1], "The valuation history could not be read, so moves in the value were not checked.", [@sheet.fact("Valuations read", 0)]) unless rows.is_a?(Array)

    dated = rows.filter_map { |r| (date = day(r["valuation_date"])) && [date, r] }.sort_by { |date, _| -date.to_time.to_i }
    @valuation_moves = []
    move_flags(dated)
  end

  # What priced each position still held: the valuation the holding itself recorded, per fund and instrument. A newer mark on another
  # instrument, or a cost or market row the fund's price policy did not use, does not age or refresh it.
  # @return [Array<Hash>, nil] one entry per fund and instrument still held; nil when the purchases could not be read
  def load_marks
    @marks = nil
    return if @held.empty?

    rows = @tools["list_portfolio_investments"] && read("list_portfolio_investments", portfolio_company_id: @company.id, query: { net_quantity_gt: 0 }, limit: LIST_LIMIT)
    return unless rows.is_a?(Array)

    groups = rows.select { |r| r["buy"] && r["net_quantity"].to_d.positive? }.group_by { |r| [r["fund"], r["instrument"]] }
    @marks = groups.map do |(fund, instrument), list|
      dated = list.filter_map { |r| (date = day(r["valuation_date"])) && [date, r["valuation_source"]] }.max_by(&:first)
      { fund: fund, instrument: instrument, date: dated&.first, source: dated&.last, valued: list.any? { |r| r["valuation_id"].present? } }
    end
  end

  def held_marks_flags
    return if @held.empty?
    return flag_for("marks_unread", "low", SECTIONS[1], "The valuations that price the holdings could not be read, so their age was not checked.", [@sheet.fact("Valuations read", 0)]) unless @marks

    unvalued_flag(@marks.reject { |m| m[:valued] })
    stale_flag(@marks.select { |m| m[:date] })
  end

  def unvalued_flag(marks)
    return if marks.empty?

    where = marks.map { |m| "#{m[:instrument]} in #{m[:fund]}" }
    names, extra = names_text(where)
    flag_for("no_valuation", "high", SECTIONS[1], "No valuation is on record for #{names}, so #{marks.size == 1 ? 'that holding is' : 'those holdings are'} carried at zero.",
             [@sheet.fact("Held positions with no valuation on record", marks.size)] + extra)
  end

  def stale_flag(marks)
    oldest = marks.min_by { |m| m[:date] }
    return unless oldest && oldest[:date] < stale_cutoff

    age = (@today - oldest[:date]).to_i
    flag_for("valuation_stale", "medium", SECTIONS[1], "The valuation that prices #{oldest[:instrument]} in #{oldest[:fund]} is #{age} days old, older than #{STALE_MONTHS} months, while the fund still holds it" \
                                                       "#{" (source: #{oldest[:source]})" if oldest[:source].present?}.",
             [@sheet.fact("Days since the valuation that prices the oldest holding", age, unit: "days"),
              @sheet.fact("Date of the valuation that prices the oldest holding", oldest[:date].iso8601, unit: "date"),
              @sheet.fact("Months after which a valuation counts as stale", STALE_MONTHS)])
  end

  # The last move of each instrument's own manual mark: the newest value against the one before it, same instrument and same source.
  # Market prices change daily and cost rows are purchase prices, so neither is "the previous valuation".
  def move_flags(dated)
    dated.select { |_, r| r["source"].blank? || r["source"] == "manual" }.group_by { |_, r| r["instrument"] }.each do |instrument, list|
      (date, now), (before_date, before) = list.first(2)
      next unless before && before["per_share_value"].to_d.positive? && now["currency"] == before["currency"]

      change = ((now["per_share_value"].to_d - before["per_share_value"].to_d) / before["per_share_value"].to_d * 100).round(1).to_f
      next if change.abs < MOVE_PERCENT

      move_flag(instrument.to_s, change, now, before, date, before_date)
    end
  end

  def move_flag(instrument, change, now, before, date, before_date)
    currency = now["currency"]
    short = instrument.delete_prefix("#{@name} ")
    facts = [@sheet.fact("#{short}: change in value per share since the previous valuation", change.abs, unit: "percent"),
             @sheet.fact("#{short}: value per share now", now["per_share_value"].to_f, unit: "currency", currency: currency),
             @sheet.fact("#{short}: value per share before", before["per_share_value"].to_f, unit: "currency", currency: currency),
             @sheet.fact("#{short}: date of the latest valuation", date.iso8601, unit: "date"),
             @sheet.fact("#{short}: date of the previous valuation", before_date.iso8601, unit: "date")]
    @valuation_moves << { instrument: short, change: change }
    effect_text, effect_facts = position_effect(instrument, now["per_share_value"].to_d - before["per_share_value"].to_d, currency, short)
    word = change.negative? ? "down" : "up"
    flag_for(change.negative? ? "valuation_down" : "valuation_up", change.negative? ? "medium" : "info", SECTIONS[1],
             "The value per share of #{instrument} is #{word} #{change.abs}% since the previous valuation, from #{money_text(before['per_share_value'].to_f, currency)} " \
             "to #{money_text(now['per_share_value'].to_f, currency)}.#{effect_text}#{' Worth asking what drove the move.' if change.negative?}", facts + effect_facts)
  end

  # What the move did to the fair value of the units each fund holds of that instrument (only where the instrument's currency is the fund's)
  # @return [Array(String, Array<String>)] the sentence (or "") and its fact ids
  def position_effect(instrument, per_share_change, currency, short)
    text = +""
    facts = []
    @held.select { |r| r["instrument"] == instrument && r["currency"] == currency && r["quantity"].to_d.positive? }.each do |r|
      amount = (r["quantity"].to_d * per_share_change).to_f.round(2)
      units = grouped_number(r["quantity"])
      text << " On the #{units} units #{r['fund']} holds, that is fair value #{amount.negative? ? 'lower' : 'higher'} by #{money_text(amount.abs, currency)}."
      facts << @sheet.fact("#{r['fund']}: #{short} units held", r["quantity"].to_f) << @sheet.fact("#{r['fund']}: change in fair value from the valuation move", amount.abs, unit: "currency", currency: currency)
    end
    [text, facts]
  end

  # ---- Income and conversions ----------------------------------------------------------------------------------------------------

  def income_flags
    since = @today.advance(months: -INCOME_MONTHS)
    cash = read("list_portfolio_cashflows", portfolio_company_id: @company.id, tag: "Actual", from_date: since.iso8601, to_date: @today.iso8601, limit: 100)
    return unless cash.is_a?(Hash)

    totals = Array(cash["totals"]).select { |t| t["tag"] == "Actual" }
    totals.each { |t| @sheet.fact("Income received in the last #{INCOME_MONTHS} months (#{t['currency']})", t["total"].to_f, unit: "currency", currency: t["currency"]) }
    debt = @held.select { |r| r["instrument_category"].to_s.casecmp?("Debt") && r["instrument_sub_category"].to_s !~ NO_CURRENT_COUPON && r["instrument"].to_s !~ NO_CURRENT_COUPON }
    return unless debt.any? && totals.sum { |t| t["total"].to_d }.zero?

    flag_for("no_income", "medium", SECTIONS[2], "#{debt.size} held non-convertible debt #{'position'.pluralize(debt.size)} but no interest or dividend has been received in the last #{INCOME_MONTHS} months.",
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
    flag_for("conversion", "low", SECTIONS[2], text, facts)
    return if merged.empty?

    flag_for("company_moved", "medium", SECTIONS[2], "Part of this company moved into #{merged.to_sentence} through a conversion across companies, so its cost and value now sit under that company.",
             [count])
  end

  # ---- KPIs ----------------------------------------------------------------------------------------------------------------------

  def kpi_flags
    # The tool answers [] both when KPIs are switched off or closed to this user and when there are none: tell them apart first
    return flag_for("kpi_unavailable", "low", SECTIONS[3], "KPIs are switched off or not open to you, so reporting was not checked.", [@sheet.fact("KPIs read", 0)]) unless Pundit.policy(@user, Kpi).index?

    rows = read("list_portfolio_kpis", portfolio_company_ids: [@company.id], sort: "kpi_report_as_of desc", limit: KPI_ROWS)
    return flag_for("kpi_unread", "low", SECTIONS[3], "The KPIs could not be read, so reporting was not checked.", [@sheet.fact("KPIs read", 0)]) unless rows.is_a?(Array)
    return flag_for("kpi_missing", "medium", SECTIONS[3], "No KPI report is on record for this company in the last 12 months.", [@sheet.fact("KPIs on record in the last 12 months", 0)]) if rows.empty?

    dated = rows.filter_map { |r| (as_of = day(r["as_of"])) && [as_of, r] }
    return if dated.empty?

    latest_date = dated.map(&:first).max
    latest = dated.select { |as_of, _| as_of == latest_date }.map(&:last)
    age = (@today - latest_date).to_i
    @kpi_dated = dated
    @kpi_age = age
    @kpi_latest_date = latest_date
    date_fact = @sheet.fact("As-of date of the latest KPI report", latest_date.iso8601, unit: "date")
    age_fact = @sheet.fact("Days since the latest KPI report", age, unit: "days")
    overdue_flag(age, age_fact, date_fact, latest.first["period"])
    latest_facts(latest)
    unit_doubt_flag(latest)
    red_flag(latest)
    kpi_figure_flags(latest, dated)
  end

  # Overdue by how often the company reports: a monthly reporter is late after 45 days, a quarterly one after 120
  def overdue_flag(age, age_fact, date_fact, period)
    limit = KPI_OVERDUE_BY_PERIOD.fetch(period.to_s, KPI_OVERDUE_DAYS)
    return if age <= limit

    flag_for("kpi_overdue", age > setting(:kpi_very_overdue_days) ? "high" : "medium", SECTIONS[3],
             "KPI reporting is overdue: the latest report is #{age} days old.",
             [age_fact, date_fact, @sheet.fact("Days after which a #{period.to_s.presence || 'periodic'} report counts as overdue", limit, unit: "days")])
  end

  # The latest figures as the company reported them, with their units and (for money) currency, for the writer to quote
  def latest_facts(latest)
    latest.first(KPI_NAMED).each do |r|
      next @sheet.fact("#{r['name']} (#{r['period']}, latest report)", "not quoted, its unit looks wrong in the records", unit: "text") if r["unit_doubtful"]

      value = [r["display_value"].presence || r["value"], r["unit"].presence].compact.join(" ")
      value += r["currency"].present? ? " #{r['currency']}" : ", currency not recorded" if r["data_type"] == "money"
      value += " (reported in #{r['original_currency']}, converted)" if r["original_currency"].present?
      @sheet.fact("#{r['name']} (#{r['period']}, latest report)", value, unit: "text")
    end
  end

  def red_flag(latest)
    red = latest.select { |r| r["rag_status"].to_s.casecmp?("red") }
    return if red.empty?

    facts = [@sheet.fact("KPIs the firm's own rule rates red", red.size), @sheet.fact("KPIs in the latest report", latest.size)]
    names, extra = names_text(red.pluck("name").uniq)
    flag_for("kpi_red", "medium", SECTIONS[3], "#{red.size} of #{latest.size} KPIs in the latest report are rated red: #{names}.", facts + extra)
  end

  def worse?(direction, delta)
    (direction == "higher_is_better" && delta.negative?) || (direction == "lower_is_better" && delta.positive?)
  end
end
