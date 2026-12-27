# frozen_string_literal: true

# Draws an answer table from a lookup of the same session (design D5, card ⑥). The rows come only from the result cache,
# never from what the model says; the header line is written by CapHive from the lookup actually made; a column the lookup
# did not return is left out; at most 50 rows are shown ("and N more"); a money column gets a Total row computed here from
# the rows shown (labelled as such when more are not shown; none at all when the lookup itself was cut). The model's title is shown small and escaped by the partial.
#
# A comparison (`pivot:`) is handed to JarvisPivot (design D10); the header, caps, money format and escaping are the same.
#
# Cells are plain strings built here (dates through l(...)) so the partial only prints them. Column names are matched
# against the cached column list with Array#&, never sent to a record (Security item 13).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑥)
module JarvisAnswerTable
  PARTIAL = "jarvis/answer_table"
  # A money string as Money#format writes it: a currency prefix, then digits with a delimiter. The minus may stand before the prefix
  # ("-₹50,000", FundMoneyReading) or after it ("₹-50,000"): read the amount with number_in, which keeps it
  MONEY = /\A(?<sign>-)?(?<prefix>[^\d\s-]+)\s?(?<number>-?[\d,]+(?:\.\d+)?)\z/
  # list_deleted_documents puts the show_deleted screen (which has Restore) on each row under this key. Only that screen's own paths
  # are drawn, so a value the lookup never wrote can't become a link.
  RESTORE_LINK_COLUMN = "deleted_list_link"
  RESTORE_LINK = %r{\A/(documents|folders)/show_deleted(\?[\w%.\-\[\]=&+]*)?\z}
  # A lookup row's own record page (`view_link`, written by the data managers). Only "/<records>/<id>" is drawn as a link.
  VIEW_LINK_COLUMN = "view_link"
  VIEW_LINK = %r{\A/[a-z_]+/\d+\z}
  # The column that names the row, in order of preference; with none of them shown, the first column carries the link
  NAME_COLUMNS = %w[investor investor_name full_name name title].freeze
  ISO_DATE = /\A\d{4}-\d{2}-\d{2}\z/
  ISO_TIME = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/
  PLAIN_NUMBER = /\A-?\d+(?:\.\d+)?\z/
  TITLE_MAX = 80
  PREFERRED_SYMBOLS = { "$" => "USD", "US$" => "USD", "£" => "GBP", "€" => "EUR", "¥" => "JPY", "₹" => "INR", "S$" => "SGD", "A$" => "AUD", "C$" => "CAD" }.freeze
  # Lists of values as at a date (four quarters of NAV, each valuation) and per-unit figures: a sum of them means nothing,
  # yet it was given to the model as "the total" (review finding 12)
  # Column names that read badly as headings
  HEADINGS = { "kpis_missing" => "KPIs missing", "kpis_never_sent" => "KPIs never sent", "kycs" => "KYCs", "kyc_verified" => "KYCs verified", "kyc_submitted" => "KYCs submitted", "kyc_to_finish" => "KYCs to finish", "kyc_status" => "KYC status",
               "investors_total" => "Investors", "fmv" => "Value", "moic" => "Multiple", "irr_percent" => "IRR %", "cost_of_remaining" => "Cost of what is held", "share_of_value_percent" => "Share of value %",
               "running_share_of_value_percent" => "Running share %", "price_age_days" => "Days since the price", "price_change_percent" => "Change %",
               "change_since_cost_percent" => "Change since cost %", "value_change_percent" => "Change %", "change_percent" => "Change %",
               "price_change_over_year_percent" => "Price change %", "revenue_change_percent" => "Revenue change %", "value_ahead_by_points" => "Price ahead of revenue (points)",
               "price_change_since_percent" => "Price change %", "revenue_change_since_percent" => "Revenue change %", "ebitda_change_since_percent" => "EBITDA change %",
               "revenue_multiple" => "Valuation / revenue", "revenue_multiple_year_before" => "A year before",
               "what_if_portfolio_change_percent" => "Change in the whole portfolio %", "share_after_percent" => "Share after %", "cost_after" => "Cost after",
               "actual_irr_percent" => "IRR now %", "scenario_irr_percent" => "IRR in the scenario %", "actual_moic" => "Multiple now", "scenario_moic" => "Multiple in the scenario",
               "scenario_dpi" => "DPI in the scenario", "grouping_field" => "Holder", "percentage" => "Share %", "fully_diluted_percentage" => "Fully diluted %",
               "difference_percent" => "Against our valuation %", "latest_against_deal_percent" => "Latest against the deal %", "valued_at_before" => "Our valuation before",
               "valued_before_on" => "Dated", "valued_at_latest" => "Our latest valuation", "change_since_date_before" => "Change since the date before",
               "valued_for_quarter" => "Valued for the quarter", "to_do" => "To do", "room_or_excess" => "Room or excess", "our_share_percent" => "Our share %",
               "change_in_points" => "Change (points)", "founders_percent" => "Founders %", "employees_percent" => "Employees %", "others_percent" => "Others %",
               "share_now_percent" => "Share now %", "amount_to_keep_share" => "To keep the share",
               "primary_amount" => "New shares", "secondary_investment" => "Existing shares", "days_idle" => "Days since last contact",
               "irr_before_fees_percent" => "IRR before fees %", "irr_after_carry_percent" => "IRR after carry %", "irr_without_percent" => "IRR without them %", "moic_without" => "Multiple without them",
               "fund_irr_percent" => "Fund's IRR %", "share_of_paid_in_percent" => "Share of money paid in %",
               "fee_percent_a_year" => "Fee % a year", "hurdle_percent_a_year" => "Hurdle % a year", "fee_check" => "Check", "fee_owed_for" => "What for",
               "at_the_letters_rate" => "At the letter's rate", "investors_share" => "Investor's share", "about_difference_with_tax" => "Difference with tax (about)" }.freeze
  # A deal's rows can hold investors who declined: its totals are in the lookup's own summary.
  # compare_portfolio_holdings carries its own total row, and list_portfolio_investments has purchases and sales in one column
  BALANCE_TOOLS = %w[list_fund_navs list_valuations list_fund_ratios list_exchange_rates list_portfolio_kpis compare_portfolio_kpis list_kpi_reports company_submissions check_papers_against_kpis
                     promises_and_results explain_margin_change prepare_board_meeting get_cap_table
                     compare_portfolio_holdings list_portfolio_investments companies_needing_attention compare_value_with_trading
                     value_by_kpi_result board_requests compare_kpi_against_kpi advisor_onboarding
                     find_in_company_documents list_fund_scenarios check_fund_limits explain loans list_deal_pipeline investor_positions fund_performance fund_fees fund_ledger check_fund_formulas].freeze
  KPI_LOOKUPS = %w[list_portfolio_kpis compare_portfolio_kpis].freeze
  NOT_ADDITIVE = /call_of_that_size|price|per_share|per_unit|rate|nav|percent|moic|irr|multiple/

  # @return [Boolean] whether a column of this lookup may be added up
  def self.additive?(tool, column) = BALANCE_TOOLS.exclude?(tool.to_s) && !column.to_s.match?(NOT_ADDITIVE)
  # How many rows are SHOWN (the cache keeps up to JarvisResultCache::MAX_CACHED_ROWS for comparisons, charts and tiles)
  MAX_SHOWN_ROWS = 50

  module_function

  # @param session [JarvisSession]
  # @param call_ref [String] the lookup to draw
  # @param columns [Array<String>] the columns the model asked for
  # @param title [String, nil]
  # @param pivot [Hash, nil] { "rows" => [...], "across" => "...", "value" => "..." } to draw a comparison instead (design D10)
  # @param only [Array<Hash>, nil] the rows to keep (JarvisRowPick)
  # @return [Hash, nil] { html:, dropped_columns:, empty_columns:, shown_columns:, notes: } or, for a refused comparison, { html: nil, refusal: };
  #   nil when the reference is unknown or expired (X14, X102)
  def render(session:, call_ref:, columns:, title: nil, pivot: nil, only: nil)
    entry = JarvisResultCache.read(session, call_ref)
    return nil unless entry

    # Only the rows asked for ("just revenue, EBITDA and PAT"), before anything is laid out or added up
    picked = JarvisRowPick.call(entry, only)
    return { html: nil, refusal: picked.refusal, notes: [] } if picked.refusal

    # KPIs over several periods: always the periods as columns, whatever was asked for
    entry, pivot = JarvisKpiLayout.call(picked.entry, columns, pivot)
    return render_pivot(session, entry, pivot, title, picked.notes) if pivot

    # Link columns are drawn as links (restore_link, row_links), never as cells the model could read out
    wanted = Array(columns).map(&:to_s) - [RESTORE_LINK_COLUMN, VIEW_LINK_COLUMN]
    # A table of KPIs without their figures says nothing ("which KPIs are in the red", Dec 21, 2026): the figure goes in before the date or status
    # (a total grouped by name has no value of its own)
    wanted.insert(wanted.index("name") + 1, "value") if KPI_LOOKUPS.include?(entry["tool"]) && wanted.include?("name") && wanted.exclude?("value") && entry["columns"].include?("value")
    wanted = speak_for_themselves(wanted, entry) if entry["tool"] == JarvisKpiRows::COMPARISON
    shown = with_unit_column(wanted & entry["columns"], entry)
    dropped = wanted - entry["columns"]
    # The total of an investments comparison is its last row: it is drawn however long the list is
    totalled, listed = entry["rows"].partition { |row| row["row_type"] == PortfolioHoldingComparison::TOTAL }
    rows = (totalled.size > 1 ? across_currencies(listed, MAX_SHOWN_ROWS - totalled.size) : listed.first(MAX_SHOWN_ROWS - totalled.size)) + totalled
    # A column with no value in any row shown (e.g. a date nobody has set yet) is not drawn; the model is told (E7 style)
    empty = shown.select { |column| rows.all? { |row| row[column].to_s.strip.empty? } }
    shown -= empty
    return { html: nil, dropped_columns: dropped, empty_columns: empty, shown_columns: [], notes: picked.notes } if shown.empty?

    # A sum over part of what matched would read as the total: a cut lookup gets no Total row
    totals = entry["cut"] ? {} : shown.select { |column| JarvisAnswerTable.additive?(entry["tool"], column) }.index_with { |column| money_total(rows.pluck(column)) }.compact
    locals = {
      header: header(session, entry), title: title.to_s.squish.truncate(TITLE_MAX).presence, columns: shown,
      labels: shown.index_with { |column| heading(entry, column) }, rows: rows.map { |row| shown.map { |column| cell(row[column]) } },
      more: [entry["total"].to_i - rows.size, 0].max, totals: shown.map { |column| totals[column] }, total_count: rows.size,
      show_totals: totals.any?, unknown_more: entry["cut"] && entry["total"].to_i <= rows.size, restore_link: restore_link(entry["rows"]),
      links: row_links(rows), link_index: link_index(rows, shown)
    }
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: locals)
    # `snapshot`: the same locals as data, kept on the turn for Jarvis activity (JarvisScreenSnapshot), never HTML
    { html: html, dropped_columns: dropped, empty_columns: empty, shown_columns: shown, shown_rows: rows.size, notes: picked.notes, snapshot: { kind: "table", locals: locals } }
  end

  # The first rows of each currency, in the order they came: a long rupee list had left the dollar total standing with no rows above it
  def across_currencies(rows, most)
    # Each row's position in the list, with its place among the rows of its own currency
    places = rows.each_index.group_by { |at| rows[at]["currency"] }.values.flat_map { |same| same.each_with_index.to_a }
    rows.values_at(*places.sort_by(&:last).first(most).map(&:first).sort)
  end

  # A KPI's figure is never drawn without its unit: 1.15 (millions) stood under 96.63 (crores) with nothing to tell them apart
  def with_unit_column(shown, entry)
    return shown if shown.exclude?("value") || entry["tool"].to_s.exclude?("kpi")

    # A figure waiting for approval must not read like the approved ones beside it
    shown += ["status"] if shown.exclude?("status") && entry["columns"].include?("status") && JarvisKpiRows.mixed?(entry["rows"])
    return shown if shown.include?("unit")
    return shown if entry["rows"].none? { |row| row["unit"].present? && row["unit"] != "number" }

    shown.dup.insert(shown.index("value") + 1, "unit")
  end

  AGAINST = { "budget" => "Budget", "investment_case" => "Investment case", "year_ago" => "A year earlier", "previous" => "Period before" }.freeze

  # Two KPIs in one table without their names, and blanks without a reason, are rows nobody can read
  def speak_for_themselves(wanted, entry)
    names = entry["rows"].pluck("name").uniq
    wanted = wanted.dup.insert(wanted.index("portfolio_company").to_i + 1, "name") if names.many? && wanted.exclude?("name")
    wanted += ["note"] if wanted.exclude?("note") && entry["columns"].include?("note") && entry["rows"].any? { |row| row["value"].nil? && row["note"] }
    wanted
  end

  # "96.63 | 93.73 | 3.1" said nowhere that 93.73 is the budget, or that 3.1 is a percentage
  def heading(entry, column)
    return HEADINGS[column] || column.humanize unless entry["tool"] == JarvisKpiRows::COMPARISON

    against = entry["rows"].filter_map { |row| row["compared_with"] }.uniq
    units = entry["rows"].filter_map { |row| row["change_unit"] }.uniq
    case column
    when "compared_value" then (AGAINST[against.first] if against.one?) || "Compared with"
    when "change" then { ["percentage points"] => "Change (points)", ["percent"] => "Change %" }.fetch(units, "Change (% or points)")
    when "change_amount" then "Change"
    else HEADINGS[column] || column.humanize
    end
  end

  # @return [String, nil] the deleted-records screen to open, from the first row that carries one
  def restore_link(rows)
    link = rows.filter_map { |row| row[RESTORE_LINK_COLUMN] }.first.to_s
    link if RESTORE_LINK.match?(link)
  end

  # The column that carries the row's link. An obligation's page is named by its title, not by the investor it is owed to
  def link_index(rows, shown)
    names = rows.any? { |row| row[VIEW_LINK_COLUMN].to_s.start_with?("/side_letter_obligations/") } ? ["title", *NAME_COLUMNS] : NAME_COLUMNS
    shown.index(names.find { |column| shown.include?(column) }) || 0
  end

  # @return [Array<String, nil>] each row's record page, by position; nil for a row with none (totals, grouped figures)
  def row_links(rows)
    rows.map { |row| row[VIEW_LINK_COLUMN].to_s[VIEW_LINK] }
  end

  # H101, H102 — the comparison; a refusal is words for the model, never a half-drawn table
  def render_pivot(session, entry, pivot, title, picked_notes = [])
    pivot = pivot.to_h.stringify_keys
    built = JarvisPivot.build(entry, rows: pivot["rows"], across: pivot["across"], value: pivot["value"])
    return { html: nil, refusal: built[:refusal], notes: [] } if built[:refusal]

    locals = built[:locals].merge(header: header(session, entry) + built[:subline], title: title.to_s.squish.truncate(TITLE_MAX).presence)
    html = ApplicationController.render(partial: JarvisPivot::PARTIAL, formats: [:html], locals: locals)
    { html: html, dropped_columns: [], empty_columns: [], shown_columns: [], shown_rows: locals[:body].size, notes: picked_notes + built[:notes], snapshot: { kind: "pivot", locals: locals } }
  end
  private_class_method :render_pivot

  # "Capital remittances · Fund II · Call 4 · status = Pending · 17 Dec 2026 09:11" — the lookup's own words and time
  def header(session, entry)
    label = JarvisFilterLabel.call(user: session.user, tool_name: entry["tool"], args: entry["args"])
    time = I18n.l(Time.zone.parse(entry["fetched_at"]), format: :abbr_date_time)
    # "· This page: Fund 1" when the server limited the lookup to the page's record (JarvisPageScope)
    # Said on everything drawn from a lookup that returned only part of what matched
    if entry["truncated"]
      total = entry["total"].to_i
      cut = total > entry["rows"].size ? "first #{entry['rows'].size} of #{total} rows" : "first #{entry['rows'].size} rows; more match"
    end
    [label, entry["picked"], ("This page: #{entry['page_scope']}" if entry["page_scope"]), cut, time].compact_blank.join(" · ")
  end

  def cell(value)
    case value
    when nil then ""
    when ISO_DATE then I18n.l(Date.iso8601(value))
    when ISO_TIME then I18n.l(Time.zone.parse(value), format: :abbr_date_time)
    when true then "Yes"
    when false then "No"
    else money(value) || value.to_s
    end
  rescue ArgumentError
    # 2026-06-31, asked for by the model: no row has it, and saying so beats an error
    value.to_s
  end

  # Currency symbols the tools write, to the currency they stand for ("$" is read as USD)
  def currency_for(symbol)
    @currency_for ||= {}
    # Shared symbols go to the currency a fund here uses: the first match in the money gem's table read "£" as Falkland
    # pounds and "¥" as yuan (review finding 14)
    @currency_for[symbol] ||= PREFERRED_SYMBOLS[symbol] || Money::Currency.table.values.find { |c| c[:symbol] == symbol }&.fetch(:iso_code)
  end

  # @param match [MatchData] of MONEY
  # @return [BigDecimal] with its minus, whichever side of the currency it stood on
  def number_in(match) = BigDecimal("#{match[:sign]}#{match[:number].delete(',')}")

  # The app's own money format for the currency (CurrencyHelper#money_to_currency: Indian 1,10,00,000.00 for INR, 1,100,000.00
  # elsewhere), so the table reads like every other screen. Text that is not money, or in a currency we do not know, is left as it is.
  def money(value, number = nil, prefix = nil)
    unless number
      match = MONEY.match(value.to_s)
      return nil unless match

      number = number_in(match)
      prefix = match[:prefix]
    end
    currency = currency_for(prefix)
    return nil unless currency

    ApplicationController.helpers.money_to_currency(Money.from_amount(number, currency), {})
  end

  # A number the way a tool writes it: a money string ("₹1,10,00,000.00"), a plain number ("47.5", 47.5) or nothing
  # @return [Hash, nil] { number: BigDecimal, prefix: "₹" or nil, scale: digits after the point }
  def amount_of(value)
    case value
    when Numeric then { number: BigDecimal(value.to_s), prefix: nil, scale: value.to_s.split(".")[1].to_s.size }
    when String
      match = MONEY.match(value)
      return { number: number_in(match), prefix: match[:prefix], scale: match[:number].split(".")[1].to_s.size } if match

      text = value.strip
      { number: BigDecimal(text), prefix: nil, scale: text.split(".")[1].to_s.size } if PLAIN_NUMBER.match?(text)
    end
  end

  # @return [String, nil] the column's total in the app's money format, nil when it is not a column of money
  def money_total(values)
    present = values.compact.reject { |value| value.to_s.strip.empty? }
    matches = present.map { |value| MONEY.match(value.to_s) }
    return nil if present.empty? || matches.any?(&:nil?)
    # ₹1,000 and $500 are not ₹1,500: a column in several currencies gets no total (as spoken_totals and the pivot do)
    return nil if matches.pluck(:prefix).uniq.size > 1

    sum = matches.sum { |match| number_in(match) }
    money(nil, sum, matches.first[:prefix])
  end
end
