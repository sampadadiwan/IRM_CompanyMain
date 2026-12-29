# frozen_string_literal: true

# Runs one tool call the browser relays for an open session of the signed-in user (design card ④).
#
#   show_table          → the answer table (or, with `pivot`, a comparison) from an earlier lookup (JarvisAnswerTable, JarvisPivot)
#   show_chart          → a chart from an earlier lookup (JarvisAnswerChart)
#   show_kpis           → up to four headline figures from earlier lookups (JarvisKpiTiles)
#                         none of the three is a lookup: not counted. B4: each IS recorded (JarvisLookup::SCREEN_ACTIONS), without a slot
#   explain             → one of the Support Assistant's explain lookups, picked by what is asked about (JarvisExplainTool); a lookup like any
#   Outbox tools        → draft and propose reminders (JarvisOutboxTools): same limits and records as a lookup, nothing is ever sent
#   anything else       → must be on the read list (JarvisToolAllowlist), within the session's limits, then run through
#                         McpToolBridge as the user: the same tools and access rules /mcp uses
#
# Each lookup writes one JarvisLookup row from what the SERVER ran (D6) and, when it returned rows, a result cache entry the
# table draws from. A repeated call_ref (a browser retry) returns the stored result without running the tool or counting
# again (E4). Refusals are normal answers (a 200 with the words for Gemini to hear), never errors.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ④), lld.md (Method Contracts › JarvisToolRunner)
class JarvisToolRunner
  NOT_ALLOWED = "That lookup is not allowed."
  UNKNOWN_REFERENCE = "unknown lookup reference"
  MAX_FIGURES = JarvisLookup::MAX_FIGURES
  # E127 — above this many rows the money cell is REPLACED by its `_spoken` words rather than followed by them (CFO review B2): a long list
  # carries no raw money for the model to improvise on, and the payload does not grow (the words are shorter than "₹36,00,00,000.00");
  # the exact figures stay in the table cache. The summary totals are always added.
  MAX_SPOKEN_ROWS = 50
  UNIT_DOUBT_NOTE = "Some KPI values (unit_doubtful: true) are impossible in their recorded unit, e.g. a figure entered in rupees under a KPI " \
                    "set to crores, or 45 entered for 45%. Never say those values, in any unit, and never convert them; say the unit looks wrong in the records and " \
                    "should be checked. Changes between periods in percent can still be said."
  NO_UNIT_NOTE = "Some KPI values have no unit recorded: say them as a plain number followed by \"units not recorded\", never with a currency, and never as crore, lakh, million or billion."
  # Owner, 2026-12-19: Jarvis said "crores are INR, millions are USD" when no currency was recorded at all
  NO_CURRENCY_NOTE = "Some KPI amounts have no currency recorded (currency is empty): say the figure with its unit only (\"966 crore\") and " \
                     "say once in the answer, not on every figure, that the currency is not recorded. Never guess rupees or dollars from the unit."
  # Spoken test, 2026-12-21: "once in the answer" had it repeated in nearly every answer of a sitting
  CURRENCY_SAID_NOTE = "Some KPI amounts have no currency recorded: say the figure with its unit only (\"966 crore\"), and never guess rupees or dollars. " \
                       "The user has been told in this conversation that the currency is not recorded: do not say it again unless they ask."
  HOLDING_MONEY = %w[invested cost_of_remaining fmv unrealized_gain realized_gain sale_proceeds portfolio_income].freeze
  PORTFOLIO_REVIEWS = %w[companies_needing_attention compare_value_with_trading company_submissions check_papers_against_kpis promises_and_results
                         explain_margin_change prepare_board_meeting value_by_kpi_result board_requests compare_kpi_against_kpi advisor_onboarding
                         list_call_and_distribution_work check_call_payments fund_cash_plan check_before_paying check_fund_limits investor_positions
                         fund_performance fund_fees fund_ledger].freeze
  WORDED = %w[companies_needing_attention find_in_company_documents company_submissions check_papers_against_kpis promises_and_results explain_margin_change
              prepare_board_meeting list_notes list_tasks about_record value_by_kpi_result board_requests compare_kpi_against_kpi
              list_call_and_distribution_work check_call_payments fund_cash_plan check_fund_limits investor_positions
              fund_performance fund_fees fund_ledger check_fund_formulas
              list_compliance_items list_compliance_limits get_compliance_item list_compliance_rules check_company_room compare_compliance_results get_compliance_setup].freeze
  # Answers with parts inside parts (a company, its limits, the room under each): every part's figures were looked up
  IN_PARTS = %w[list_compliance_limits get_compliance_item list_compliance_rules check_company_room compare_compliance_results get_compliance_setup].freeze
  SNAPSHOT_MONEY = %w[money_paid fmv unrealized_gain sale_proceeds].freeze
  # The figures of a KPI row that are in the KPI's own unit
  KPI_AMOUNTS = %w[value compared_value change_amount change_per_month].freeze
  # A price per unit is said as it is written: in the words for large amounts 90.33 and 90.72 both came out near "90"
  # The papers' own links are for an assistant that writes them; Jarvis speaks
  SUBMISSION_SCREEN_ONLY = %w[view_link paper_links row_type].freeze
  # Lookups whose rows are each about a period, which must be said
  BY_PERIOD = %w[company_submissions check_papers_against_kpis promises_and_results explain_margin_change prepare_board_meeting compare_kpi_against_kpi].freeze
  HOLDING_SCREEN_ONLY = %w[view_link as_of average_cost_per_unit_spoken price_per_unit_spoken previous_price_spoken
                           deal_price_spoken valued_at_before_spoken valued_at_after_spoken valued_at_latest_spoken].freeze
  # get_cap_table, view new_round: the round's money, in the cap table's currency
  ROUND_MONEY = %w[amount_to_keep_share raise_amount pre_money post_money price_per_unit].freeze
  # Money columns that say how big a row is, most telling first
  SIZE_COLUMNS = %w[outstanding overdue due_amount committed_amount call_amount amount fmv total net_payable collected_amount].freeze
  NAME_COLUMNS = %w[investor investor_name portfolio_company group_name name full_name title folio_id].freeze
  # KPI units that are an amount, so a KPI in them is money and has a currency
  MONEY_UNITS = %w[crores lakhs millions thousands billions].freeze
  UNIT_WORDS = { "crore" => "crore", "crores" => "crore", "lakh" => "lakh", "lakhs" => "lakh", "million" => "million", "millions" => "million",
                 "billion" => "billion", "billions" => "billion", "thousand" => "thousand", "thousands" => "thousand" }.freeze
  CUT_NOTE = "This list is cut: more records match than were returned. Never count, add up or call these rows the total or all of them; " \
             "say how many match (row_count) if given, and for a total or a count call the lookup again with aggregate."
  UNAPPROVED_NOTE = "Figures with status unapproved are in but not approved yet: say so if you quote one."
  # What a KPI row says that the model never speaks or filters on. The full row stays in the cache for the table, chart and tiles; 278 full
  # rows were 196 KB of text for one question (Dec 21, 2026)
  KPI_SCREEN_ONLY = %w[id view_link as_of compared_as_of data_type denomination category display_value original_value original_currency entry_source tag_list].freeze
  # Fixed reason codes stored on a lookup row (the row keeps no free text)
  # CFO review B7 — argument hints (see bare_field_hint, unknown_key_problem)
  RANSACK_PREDICATE = /_(eq|not_eq|in|not_in|lt|lteq|gt|gteq|cont|not_cont|i_cont|start|not_start|end|not_end|matches|does_not_match|null|not_null|present|blank|true|not_true|false|not_false|(cont|eq|in|lt|gt|lteq|gteq|start|end)_(any|all))\z/
  ARGUMENT_FALLBACK = "The lookup could not run with these arguments."
  QUERY_CONTROL_KEYS = %w[s g m aggregate_field group_by].freeze
  REASONS = { "not_allowed" => NOT_ALLOWED }.freeze
  # compare_with, as it is said after a change (change_words)
  AGAINST_WORDS = { "budget" => "budget", "investment_case" => "the investment case", "year_ago" => "a year earlier", "previous" => "the period before" }.freeze

  # slot: which part of the panel the screen_html belongs in (table, chart, tiles); replace_chart: this chart replaces one already drawn this turn
  # navigate / highlight (add-jarvis-wow phase 5): a path the server built, or a key from its own list; the panel acts on them
  Result = Struct.new(:for_model, :screen_html, :slot, :replace_chart, :navigate, :navigate_label, :highlight, keyword_init: true)
  SCREEN_TOOLS = { "show_table" => :show_table, "show_chart" => :show_chart, "show_kpis" => :show_kpis, "build_deck" => :build_deck,
                   "explain_last_answer" => :explain_last_answer }.freeze
  # add-jarvis-slow-brain: asking for, agreeing to and stopping a deep dive. Not lookups: nothing is counted and no lookup row is written.
  DEEP_TOOLS = { "deep_answer" => :deep_answer, "approve_deep_dive" => :approve_deep_dive, "cancel_deep_dive" => :cancel_deep_dive,
                 "start_review" => :start_review, "write_note" => :write_note }.freeze

  # add-jarvis-wow phase 5: where the user is, opening a record, ringing a named thing. None is a lookup: nothing is counted or recorded as one.
  GHOST_TOOLS = { "current_page" => :current_page, "navigate_to" => :navigate_to, "highlight" => :highlight }.freeze

  # @return [Result]
  def self.call(session:, call_ref:, name:, args:, turn_seq:)
    # A plain Hash: the bridge symbolizes keys, which an indifferent-access hash would turn straight back into strings
    new(session:, call_ref:, name:, args: args.to_h.to_hash, turn_seq:).call
  end

  def initialize(session:, call_ref:, name:, args:, turn_seq:)
    @session = session
    @call_ref = call_ref
    @name = name.to_s
    @args = args.deep_stringify_keys
    @turn_seq = turn_seq.to_i
    @started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # Whatever the call was (a lookup, a repeat, a refusal), the model's copy leaves here, without email addresses
  def call
    answer.tap { |result| result.for_model = as_sent(result.for_model) }
  end

  private

  # The model's copy of an answer: what its fields mean is added, email addresses are taken out
  def as_sent(for_model) = JarvisPrivateText.without_addresses(JarvisFieldMeanings.add(@name, for_model))

  def answer
    return screen(SCREEN_TOOLS[@name]) if SCREEN_TOOLS.key?(@name)
    return deep_tool(DEEP_TOOLS[@name]) if DEEP_TOOLS.key?(@name)
    return ghost_tool(GHOST_TOOLS[@name]) if GHOST_TOOLS.key?(@name)

    existing = JarvisLookup.find_by(jarvis_session_id: @session.id, call_ref: @call_ref)
    return replay(existing) if existing

    tools = JarvisToolAllowlist.tools_for(user: @session.user, entity: @session.entity, recorder: recorder, session: @session)
    tool = tools[@name]
    # X11 — not on the list, or not offered to this user: nothing is run
    return refuse("not_allowed", NOT_ALLOWED) unless tool

    # The page limit ("This page: Fund 1"): forced into the arguments here, on the server, before anything runs. A lookup that cannot
    # be limited is refused (not counted: no slot is taken), because running it would answer across records the owner asked to leave out.
    if tool.is_a?(McpToolBridge::Tool) && (scope = JarvisPageScope.active(@session))
      scoped = JarvisPageScope.apply(scope, tool, @args)
      return refuse("page_scope", scoped.refusal) if scoped.refusal

      @args = scoped.args
      @scope_label = JarvisPageScope.label(scope)
    end

    # The Outbox tools (phase 6) are told which call they answer and the session's page limit; they apply the limit to their own records
    # (JarvisOutboxTools), since they are not MCP lookups JarvisPageScope can force a filter into
    if tool.is_a?(JarvisOutboxTools::Tool)
      page_scope = JarvisPageScope.active(@session)
      tool.bind(call_ref: @call_ref, turn_seq: @turn_seq, page_scope: page_scope)
      @scope_label = JarvisPageScope.label(page_scope) if page_scope && tool.name.start_with?("draft_")
    end

    # The distribution tools check the page limit against the distribution or fund they are asked about
    if tool.is_a?(JarvisDistributionTools::Tool)
      page_scope = JarvisPageScope.active(@session)
      tool.bind(turn_seq: @turn_seq, page_scope: page_scope)
      @scope_label = JarvisPageScope.label(page_scope) if page_scope
    end

    # A plan is only a draft on screen: it needs the turn it was asked in
    tool.bind(turn_seq: @turn_seq) if tool.is_a?(JarvisPlanTools::Tool)

    # `explain` reads through lookups JarvisPageScope does not see: it checks the page limit against the records it is asked about
    if tool.is_a?(JarvisExplainTool::Tool) && (scope = JarvisPageScope.active(@session))
      tool.bind(page_scope: scope)
      @scope_label = JarvisPageScope.label(scope)
    end

    # An argument the lookup cannot use is answered at once and costs the session nothing
    problem = (tool.respond_to?(:check) && tool.check(@args)) || unknown_key_problem(tool)
    return refuse_arguments(problem) if problem

    limit = take_a_slot
    return refuse(limit.first == :session_limit ? "session_limit" : "minute_limit", JarvisLimits.lookup_refusal_message(*limit)) unless limit == true

    run(tool)
  rescue ActiveRecord::RecordNotUnique
    # Two relays of one call_ref raced: the first to commit wins, the other repeats its answer (E4)
    replay(JarvisLookup.find_by!(jarvis_session_id: @session.id, call_ref: @call_ref))
  end

  # E5, E6, E21 — the limits are checked and the count taken under the session's row lock
  def take_a_slot
    @session.with_lock { JarvisLimits.lookup_allowed!(@session) }
  end

  def recorder
    @recorded = {}
    ->(**info) { @recorded.merge!(info) }
  end

  def run(tool)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    raw = tool.execute(**@args)
    return run_own(raw, started) if own_tool?(tool)

    duration = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    body, cut = raw.is_a?(String) ? McpToolBridge.split_cut(raw) : [raw, nil]
    data = parse(body)
    # A refusal is an {"error": …} object, or a plain sentence such as "Fund not found or access denied" (get_ tools)
    error = data.is_a?(Hash) ? data["error"] : (data.is_a?(String) && data)
    data = rows_of_aggregate(with_compared_money(with_snapshot_money(with_holding_money(data)))) unless error
    rows = error ? [] : rows_of(data)
    # "limited" there says more rows exist, and not how many: no totals are drawn or checked over part of a list
    drawn_cut = cut || ({ "total_count" => nil } if nested_rows(data) && data["limited"])
    fetched_at = Time.current
    store_rows(rows, fetched_at, drawn_cut) if rows.any?
    hint = error && bare_field_hint
    error = [error.to_s.presence || ARGUMENT_FALLBACK, hint].compact.join(" ") if error && (hint || error.to_s.blank?)
    @recorded[:reason] = "invalid_arguments" if hint && @recorded.is_a?(Hash) && @recorded[:reason].blank?
    for_model = error ? error.to_s : for_model_of(data, drawn_cut)
    record(outcome: error ? "error" : "ok", reason: error ? @recorded[:reason] : nil, row_count: error ? nil : rows.size,
           figures: error ? nil : (totals_beside(data) + figures_of(rows, drawn_cut) + snapshot_figures(data) + figures_in_words(rows + part_rows(data)) + part_rows(data).flat_map { |row| row.values.grep(Numeric) }).uniq.first(MAX_FIGURES), duration_ms: duration, for_model:)
    auto = JarvisAutoTable.render(session: @session, call_ref: @call_ref, tool: @name, args: @args, rows:)
    Result.new(for_model:, screen_html: auto, slot: ("table" if auto))
  end

  # CFO review B7 — the model guesses argument names (`query: {fund_id: 11}`, `filter:`, `funds:`). The answer it gets back must name the
  # fix so its one retry is right; an empty or "lookup failed" answer for an argument problem teaches it nothing.

  # A top-level key the tool does not take: said with the keys it does take and where conditions go. Costs no slot.
  def unknown_key_problem(tool)
    return unless tool.is_a?(McpToolBridge::Tool)

    allowed = tool.parameters_schema.fetch("properties", {}).keys
    unknown = @args.keys - allowed
    return if unknown.empty?

    fixes = unknown.filter_map do |key|
      value = @args[key]
      # fund_ids for a lookup that takes one fund at a time
      next "Use #{key.delete_suffix('s')}, one at a time, instead of #{key}" if allowed.include?(key.delete_suffix("s"))
      next "Use #{key}s, a list, instead of #{key}" if allowed.include?("#{key}s")

      "#{key} is not an argument; for a condition on #{key} use query: {\"#{key}_eq\": #{value.is_a?(Hash) || value.is_a?(Array) ? '...' : value.to_json}}" if allowed.include?("query") && !value.is_a?(Hash)
    end
    # A lookup with no query was told to use one, and its one retry was wasted
    words = "Conditions go inside query, each key ending in a predicate such as _eq, _in, _gteq or _cont (fund_id_eq, not fund_id). " if allowed.include?("query")
    "#{tool.name} does not take #{unknown.join(', ')}. It takes: #{allowed.join(', ')}. #{words}#{fixes.join('. ')}".strip
  end

  # A condition inside query with no Ransack predicate (`fund_id`): Ransack drops it, so the tool refuses; say the key to use instead.
  def bare_field_hint
    query = @args["query"]
    return unless query.is_a?(Hash)

    bare = query.keys.map(&:to_s).reject { |key| QUERY_CONTROL_KEYS.include?(key) || key.match?(RANSACK_PREDICATE) }
    return if bare.empty?

    "A condition in query needs a predicate: use #{bare.map { |key| "#{key}_eq" }.join(', ')} (or _in for a list), not #{bare.join(', ')}."
  end

  def own_tool?(tool)
    [JarvisLookupTools::Tool, JarvisExplainTool::Tool, JarvisOutboxTools::Tool, JarvisBriefingTool::Tool, JarvisDistributionTools::Tool, JarvisPlanTools::Tool].any? { |type| tool.is_a?(type) }
  end

  # A lookup Jarvis answers itself: the tool says what the model hears and which rows the table draws from
  def run_own(raw, started)
    duration = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    # `explain` can be told no ("not found or no access"): recorded as an error, so it never counts as an answer that was looked up
    if raw["error"]
      record(outcome: "error", duration_ms: duration, for_model: raw["error"])
      return Result.new(for_model: raw["error"])
    end

    rows = raw["rows"]
    store_rows(rows, Time.current) if rows.any?
    # read_briefing draws a card that is not rows: it hands its own figures and the snapshot Jarvis activity shows later
    JarvisScreenSnapshot.add(@session, @turn_seq, raw["snapshot"]) if raw["snapshot"]
    for_model = raw["words"] || for_model_of(raw["data"])
    # read_briefing (D65, E412): the model hears the first few lines and that the rest are on screen
    for_model = for_model.merge("more" => raw["more"]) if raw["more"] && for_model.is_a?(Hash)
    record(outcome: "ok", row_count: rows.size, figures: raw["figures"] || figures_of(rows), duration_ms: duration, for_model:)
    Result.new(for_model: for_model, screen_html: raw["screen_html"], slot: raw["slot"])
  end

  def refuse_arguments(problem)
    record(outcome: "error", reason: "invalid_arguments")
    Result.new(for_model: problem)
  end

  # H108, E123–E127 — the exact figures plus the words to SPEAK them in the firm's style: a `<column>_spoken` next to each money value
  # (only while a result is small enough to read out) and, always, a summary with each money column's total
  def for_model_of(data, cut = nil)
    rules = spoken_rules
    nested = nested_rows(data)
    list = nested || (data.is_a?(Array) ? data : [data]).grep(Hash)
    spoken = data
    if data.is_a?(Array)
      long = list.size > MAX_SPOKEN_ROWS
      spoken = data.map { |row| row.is_a?(Hash) ? with_spoken_fields(row, rules, replace: long) : row }
    elsif nested
      # The rows inside are what is read out: their money gets its words, and they are what is counted
      spoken = data.merge("rows" => nested.map { |row| with_spoken_fields(row, rules, replace: nested.size > MAX_SPOKEN_ROWS) })
      # Totals the server worked out beside the rows (a deal's) are said too, or the model would add the rows up itself
      spoken = spoken.merge("summary" => with_spoken_totals(data["summary"], rules)) if data["summary"].is_a?(Hash)
    elsif data.is_a?(Hash)
      spoken = with_spoken_fields(data, rules)
      held = snapshot_holdings(data)
      # The holdings inside a snapshot are read out like any money
      spoken = spoken.merge("returns_by_holding" => held.map { |row| with_spoken_fields(row, rules).compact }) if held
    end
    # The total row of an investments comparison is not one of the investments
    counted = list.size
    counted += list.sum { |row| row["row_type"] == PortfolioHoldingComparison::TOTAL ? row["rows_not_listed"].to_i - 1 : 0 } if compared_holdings? || @name == "get_cap_table"
    # The last row names the companies with nothing to raise: it is not one that needs attention. Those left out by a limit are
    counted += list.sum { |row| row["row_type"] == PortfolioAttention::OTHERS ? row["rows_not_listed"].to_i - 1 : 0 }
    # Nor is a total of fees a row of them, or an investor
    totals = @name == "fund_fees" ? list.select { |row| row["row_type"] == PortfolioHoldingComparison::TOTAL } : []
    counted -= totals.size
    summary = { "row_count" => counted, "totals" => spoken_totals(list, rules, cut:) }
    summary = JarvisKpiRows.counts(list).merge("totals" => {}, **JarvisKpiRows.worth_saying(list)) if @name == JarvisKpiRows::COMPARISON
    # An aggregate count is one object: its row_count of 1 read as "1" (finding 5)
    summary = { "count" => data["count"] } if data.is_a?(Hash) && data.key?("count") && data.keys.size <= 2
    notes = []
    if cut
      # The true count (nil when it cannot be said), never the number of rows that came back
      summary.merge!("row_count" => cut["total_count"], "rows_returned" => list.size, "truncated" => true).compact!
      notes << CUT_NOTE
    end
    largest = largest_rows(list, rules) unless cut
    summary["largest"] = largest if largest
    # One investor can owe on several calls: the server counts them, so the model never counts rows as investors
    investors = (list - totals).filter_map { |row| row["investor"] unless row["row_type"] == PortfolioAttention::OTHERS }.uniq
    summary["investors"] = investors.size if investors.any? && !cut
    notes << NO_UNIT_NOTE if kpi_without_unit?(list)
    notes << currency_note if list.any? { |row| kpi?(row) && row.key?("currency") && row["currency"].blank? && MONEY_UNITS.include?(row["unit"].to_s) }
    notes << UNIT_DOUBT_NOTE if list.any? { |row| kpi?(row) && row["unit_doubtful"] }
    notes << UNAPPROVED_NOTE if list.any? { |row| kpi?(row) && row["status"] == "unapproved" }
    summary["note"] = notes.join(" ") if notes.any?
    answer = { "call_ref" => @call_ref, "data" => spoken, "summary" => summary }
    # What is empty for a row says nothing; the columns are named once, for a table or chart
    return answer.merge("data" => spoken.map { |row| slim_holding(row) }, "columns" => list.first.keys - screen_only) if (compared_holdings? || PORTFOLIO_REVIEWS.include?(@name)) && spoken.is_a?(Array) && list.any?
    return answer unless spoken.is_a?(Array) && list.any? && list.all? { |row| kpi?(row) }

    # The columns are named once, so a table or chart can still ask for one the rows no longer show the model
    answer.merge("data" => spoken.map { |row| slim_kpi(row) }, "columns" => list.first.keys - ["view_link"])
  end

  # The missing currency is said with the first KPI answer of the sitting only
  def currency_note
    told = JarvisLookup.where(jarvis_session_id: @session.id, outcome: "ok", tool_name: %w[list_portfolio_kpis compare_portfolio_kpis])
                       .exists?(["turn_seq < ?", @turn_seq])
    told ? CURRENCY_SAID_NOTE : NO_CURRENCY_NOTE
  end

  def kpi?(row) = @name.to_s.include?("kpi") && row.key?("value") && !row["value"].is_a?(Hash)

  # An investment as the model reads it: no link, no empty column, one form of the date, and no words for nothing
  # A submission keeps its as_of: there it is the period the row is about
  def slim_holding(row) = row.except(*screen_only).compact.reject { |key, value| key.end_with?("_spoken") && value.start_with?("0 ") }

  def screen_only = BY_PERIOD.include?(@name) ? SUBMISSION_SCREEN_ONLY : HOLDING_SCREEN_ONLY

  # Only what an answer needs: whose, which KPI, when, how much, against what
  def slim_kpi(row)
    slim = row.except(*KPI_SCREEN_ONLY)
    # The date is dropped in its screen form only when the ISO one is there to be read
    slim["as_of"] = row["as_of"] if row["as_of_date"].blank?
    slim.delete("standard_kpi_name") if row["standard_kpi_name"] == row["name"]
    slim.delete("status") if row["status"] == "approved"
    slim.delete("unit_doubtful") unless row["unit_doubtful"]
    # The stored change is 0.0 until it is worked out, and it is not worked out for a figure waiting for approval: Sahaay's +4.3% was "0.0%"
    slim.delete("percentage_change") if row["status"] == "unapproved" || row["percentage_change"].to_s.delete("%").to_f.zero?
    slim.compact
  end

  def kpi_without_unit?(list) = list.any? { |row| kpi?(row) && row["value"] && kpi_unit_kind(row).nil? }

  def spoken_rules = JarvisHouseRule.for_session(@session)

  def money_of(value)
    match = value.is_a?(String) && JarvisAnswerTable::MONEY.match(value)
    currency = match && JarvisAnswerTable.currency_for(match[:prefix])
    currency ? [JarvisAnswerTable.number_in(match), currency, match[:prefix]] : nil
  end

  def with_spoken_fields(row, rules, replace: false)
    out = row.each_with_object({}) do |(key, value), acc|
      amount, currency = money_of(value)
      words = JarvisSpokenMoney.say(amount, currency, style: rules.amount_style, decimals: rules.spoken_decimals) if amount
      acc[key] = value unless words && replace
      acc["#{key}_spoken"] = words if words
    end
    out["value_spoken"] = kpi_spoken(row) if kpi?(row) && !row["value"].nil?
    # compare_portfolio_kpis: what the figure is set against is said in the same unit
    out["compared_value_spoken"] = kpi_spoken(row.merge("value" => row["compared_value"])) if kpi?(row) && row["compared_value"]
    # A change in the KPI's own unit ("10", "0.82 crore") is said like any figure of it
    out["change_spoken"] = change_words(row) if kpi?(row) && row["change"] && row["change_unit"]
    %w[change_amount change_per_month].each { |key| out["#{key}_spoken"] = kpi_spoken(row.merge("value" => row[key])) if kpi?(row) && row[key] }
    out
  end

  # A lookup's own summary: its amounts, and those in its short lists ("new shares by source")
  def with_spoken_totals(summary, rules)
    lists = summary.select { |_key, value| value.is_a?(Array) && value.all?(Hash) }
    with_spoken_fields(summary, rules).merge(lists.transform_values { |list| list.map { |row| with_spoken_fields(row, rules) } })
  end

  # "18 percent below budget". Given -18.0 and "percent" apart, it was said as "18 percentage points" (spoken test, Dec 21, 2026)
  def change_words(row)
    change = row["change"].to_d
    against = AGAINST_WORDS.fetch(row["compared_with"].to_s, "the earlier figure")
    return "level with #{against}" if change.zero?

    higher, lower = PortfolioKpiComparison::PLANS.key?(row["compared_with"].to_s) ? %w[above below] : ["up on", "down on"]
    "#{change.abs.to_s('F').delete_suffix('.0')} #{row['change_unit']} #{change.positive? ? higher : lower} #{against}"
  end

  # How a KPI value is said, from the unit the row carries (list_portfolio_kpis: data_type, denomination, unit, currency); nil when no
  # unit is recorded, which is the case the model must not dress up with a currency (CFO review B2: "quarterly revenue is 9,300")
  def kpi_unit_kind(row)
    type = row["data_type"].to_s.downcase
    unit = row["unit"].to_s.downcase.strip
    return :percentage if type == "percentage" || unit == "%"
    return :money if type == "money" || UNIT_WORDS.key?(row["denomination"].to_s.downcase) || UNIT_WORDS.key?(unit)
    return :number if type == "numeric" || unit == "number"

    nil
  end

  def kpi_spoken(row)
    return "not said: the recorded unit looks wrong" if row["unit_doubtful"]

    number = kpi_number(row["value"])
    case kpi_unit_kind(row)
    when :percentage then "#{number} percent"
    # A runway is "19.32 months", not a bare number
    when :number then row["unit"] == "months" ? "#{number} months" : number
    when :money then kpi_money_words(row, number)
    else "#{number}, units not recorded"
    end
  end

  # The number is in the KPI's denomination ("7,560" crores IS 7,560 crore): the denomination word follows it, never converted
  def kpi_money_words(row, number)
    scale = UNIT_WORDS[row["denomination"].to_s.downcase] || UNIT_WORDS[row["unit"].to_s.downcase]
    code = row["currency"].to_s.upcase.presence
    currency = JarvisSpokenMoney::CURRENCY_WORDS.fetch(code, code) if code
    # That no currency is recorded is said by the lookup's note, once: on every figure it was read out three times in a sentence
    return [number, scale, currency].compact.join(" ") if scale
    return "#{number}, units not recorded" unless currency

    JarvisSpokenMoney.say(BigDecimal(row["value"].to_s), code, style: spoken_rules.amount_style, decimals: spoken_rules.spoken_decimals)
  rescue ArgumentError
    "#{number}, units not recorded"
  end

  # 7560.0 -> "7,560", 12.5 -> "12.5", 3252231687 -> "3,252,231,687"
  def kpi_number(value)
    decimal = BigDecimal(value.to_s)
    # The sign is said as a word, as for money: a loss of 1.52 crore was handed over as "1.52 crore" (review, Dec 21, 2026)
    sign = decimal.round(2).negative? ? "minus " : ""
    whole, fraction = decimal.abs.round(2).to_s("F").split(".")
    grouped = whole.reverse.scan(/\d{1,3}/).join(",").reverse
    fraction = fraction.to_s.sub(/0+\z/, "")
    "#{sign}#{fraction.empty? ? grouped : "#{grouped}.#{fraction}"}"
  rescue ArgumentError
    value.to_s
  end

  # { "due_amount" => { "value" => "₹4,20,00,000.00", "spoken" => "4.2 crore rupees" } } for every column that is money throughout
  # A cut list has no totals: the sum of the rows returned is not the answer to anything
  def spoken_totals(list, rules, cut: nil)
    return {} if cut

    list.flat_map(&:keys).uniq.select { |column| JarvisAnswerTable.additive?(@name, column) }.each_with_object({}) do |column, totals|
      values = list.filter_map { |row| row[column] unless row[column].to_s.strip.empty? }
      parsed = values.map { |value| money_of(value) }
      next if parsed.empty? || parsed.any?(&:nil?) || parsed.map(&:last).uniq.size != 1

      sum = parsed.sum(&:first)
      currency = parsed.first[1]
      totals[column] = { "value" => JarvisAnswerTable.money(nil, sum, parsed.first.last),
                         "spoken" => JarvisSpokenMoney.say(sum, currency, style: rules.amount_style, decimals: rules.spoken_decimals) }
    end
  end

  # The tool's JSON text (or the bridge's own error hash), as Ruby
  def parse(raw)
    return raw.deep_stringify_keys if raw.is_a?(Hash)

    JSON.parse(raw.to_s)
  rescue JSON::ParserError
    { "error" => "lookup failed" }
  end

  # Holdings come as plain numbers in the fund's currency (/mcp clients add them up). Jarvis needs money as money: said in
  # crore or million, totalled, and drawn with its symbol instead of "143346024.0".
  def with_holding_money(data)
    return data unless %w[list_portfolio_holdings companies_needing_attention value_by_kpi_result].include?(@name) && data.is_a?(Array)

    data.map { |row| row.is_a?(Hash) && row["currency"].present? ? row.merge(money_columns(row, HOLDING_MONEY, row["currency"])) : row }
  end

  # get_portfolio_company_snapshot: its holdings are plain numbers too, one row for each fund and instrument
  def with_snapshot_money(data)
    return data unless snapshot_holdings(data)

    data.merge("returns_by_holding" => snapshot_holdings(data).map do |row|
      row["currency"].present? ? row.merge(money_columns(row, SNAPSHOT_MONEY, row["currency"])) : row
    end)
  end

  # The holdings of a company snapshot, nil for any other answer or a company we hold nothing in
  def snapshot_holdings(data)
    return unless @name == "get_portfolio_company_snapshot" && data.is_a?(Hash)

    list = data["returns_by_holding"]
    list if list.is_a?(Array) && list.any? && list.all?(Hash)
  end

  # compare_portfolio_holdings: amounts in the fund's currency, and prices per unit in the instrument's
  def with_compared_money(data)
    # A company's whole valuation is in its instrument's currency
    return data.map { |row| row.merge(money_columns(row, %w[company_valuation], row["instrument_currency"])) } if @name == "compare_value_with_trading" && data.is_a?(Array)
    return data.map { |row| row["currency"].present? ? row.merge(money_columns(row, ROUND_MONEY, row["currency"])) : row } if @name == "get_cap_table" && data.is_a?(Array)
    return data unless compared_holdings? && data.is_a?(Array)

    data.map do |row|
      priced = row["instrument_currency"].present? ? money_columns(row, PortfolioHoldingComparison::INSTRUMENT_MONEY, row["instrument_currency"]) : {}
      row.merge(money_columns(row, PortfolioHoldingComparison::MONEY, row["currency"])).merge(priced)
    end
  end

  def money_columns(row, columns, currency)
    row.slice(*columns).compact.transform_values { |value| ApplicationController.helpers.money_to_currency(Money.from_amount(value.to_d, currency), {}) }
  end

  def compared_holdings? = @name == "compare_portfolio_holdings"

  # The lookup was asked for in the order of some other column, so its own first rows are the ranking
  def sorted_by_other?(column)
    query = @args["query"]
    sort = (@args["sort"].presence || (query["s"] if query.is_a?(Hash))).to_s
    sort.present? && sort.split.first != column
  end

  # The three largest rows by the first size column, ranked here: the model ranked unsorted or cut rows itself and could
  # miss the real largest (review finding 9). Only for a whole list in one currency.
  def largest_rows(list, rules)
    # Already ranked, with a total row that would come out as the largest: one order, one summary
    return if compared_holdings? || PORTFOLIO_REVIEWS.include?(@name)

    column = SIZE_COLUMNS.find { |name| list.any? { |row| money_of(row[name]) } }
    # "Rank by multiple" came back in order, and these three, by value, were read out instead: CareFirst 1.73 before Aster 2.2 (Dec 21, 2026)
    return if column && sorted_by_other?(column)

    label = NAME_COLUMNS.find { |name| list.any? { |row| row[name].present? } }
    return unless column && label && list.size > 1

    sized = list.filter_map { |row| (money = money_of(row[column])) && [row, money] }
    return if sized.map { |_, money| money[1] }.uniq.size > 1

    repeated = list.map { |row| row[label] }.tally.any? { |_, n| n > 1 }
    sized.max_by(3) { |_, money| money[0] }.map do |row, (amount, currency, _prefix)|
      name = [row[label], (row["capital_call"] || row["capital_distribution"] || row["fund"] if repeated)].compact.join(", ")
      { "name" => name, column => row[column],
        "spoken" => JarvisSpokenMoney.say(amount, currency, style: rules.amount_style, decimals: rules.spoken_decimals) }
    end
  end

  # A grouped or per-currency aggregate ({groups: [...]}, {totals_by_currency: [...]}) becomes one row per group, with
  # each total as its formatted money: before, only the top-level `currency` reached the cache, so a total by call could
  # not be drawn, put on a tile or said, and the model read raw numbers. A single total gets the same money form.
  def rows_of_aggregate(data)
    return data unless data.is_a?(Hash)

    list = data["groups"] || data["totals_by_currency"]
    return money_row(data) unless list.is_a?(Array)

    list.grep(Hash).map { |row| money_row(data.slice("currency").merge(row)) }
  end

  def money_row(row)
    return row.except("total_display").merge("total" => row["total_display"]) if row["total_display"]
    # Holdings are summed as plain numbers beside a currency (see with_holding_money): "947223000.0" for a sector
    return row unless @name == "list_portfolio_holdings" && row["total"].is_a?(Numeric) && row["currency"].present?

    row.merge("total" => ApplicationController.helpers.money_to_currency(Money.from_amount(row["total"].to_d, row["currency"]), {}))
  end

  # A list tool answers an array of rows; a get tool or an aggregate answers one object (a single row of its scalars)
  def rows_of(data)
    # Some lookups put their rows inside {"rows": …, "limited": …}: kept as one record, "show the conversion" had nothing to draw (Dec 21, 2026)
    list = nested_rows(data) || (data.is_a?(Array) ? data : [data])
    list.filter_map { |row| row.is_a?(Hash) ? row.select { |_key, value| scalar?(value) } : nil }
  end

  def nested_rows(data)
    return data["rows"] if data.is_a?(Hash) && data["rows"].is_a?(Array) && data["rows"].all?(Hash)

    # "How is our investment in CareFirst" had one row of id and name to draw: its holdings are the rows
    snapshot_holdings(data)&.map { |row| { "portfolio_company" => data["name"] }.merge(row) }
  end

  def scalar?(value)
    value.nil? || [String, Numeric, true, false].any? { |type| type === value } # rubocop:disable Style/CaseEquality
  end

  # `total` is how many records matched, which for a cut list is more than the rows kept
  def store_rows(rows, fetched_at, cut = nil)
    # Drawn as a person writes it: 96.63 crores, not 96.6276277 (four decimals below 1, so a small figure does not read as zero)
    rows = rows.map { |row| kpi?(row) && row["value"] ? row.merge("value" => drawn_value(row["value"])) : row }
    # page_scope: the label of the record the server limited this lookup to (the table header says "This page: Fund 1")
    JarvisResultCache.write(@session, @call_ref, {
      tool: @name, args: @args, columns: rows.first.keys, rows: rows, total: cut&.dig("total_count") || rows.size, truncated: (true if cut),
      fetched_at: fetched_at.iso8601, page_scope: @scope_label
    }.compact)
  end

  def drawn_value(value)
    number = JarvisAnswerTable.amount_of(value)&.fetch(:number)
    decimals = number&.abs.to_f < 1 ? 4 : 2
    # Text that is not a number, or already short, is left exactly as it came
    return value if number.nil? || number == number.round(decimals)

    number.round(decimals).to_s("F")
  end

  # The numbers the answer carried (for the spoken-figure check, phase 3): the row count, each money column's total, then the
  # individual numbers, at most 100
  def figures_of(rows, cut = nil)
    # A cut list's true count may be said; a total of the rows returned may not
    numbers = [cut ? cut["total_count"] : rows.size].compact
    (cut ? {} : rows.first.to_h).each_key do |column|
      next unless JarvisAnswerTable.additive?(@name, column)

      total = JarvisAnswerTable.money_total(rows.pluck(column))
      numbers << BigDecimal(total.gsub(/[^\d.-]/, "")).to_f if total
    end
    rows.each do |row|
      row.each_value do |value|
        number = number_of(value)
        numbers << number if number
      end
      numbers.concat(kpi_scaled(row))
    end
    numbers.uniq.first(MAX_FIGURES)
  end

  # What a snapshot says outside its holdings: each fund's total and the latest price
  def snapshot_figures(data)
    return [] unless @name == "get_portfolio_company_snapshot" && data.is_a?(Hash)

    ([data["latest_valuation"]] + Array(data["fmv_by_fund"])).grep(Hash).flat_map { |row| row.values.filter_map { |value| JarvisAnswerTable.amount_of(value)&.fetch(:number)&.to_f } }
  end

  # about_record keeps its rows inside its parts (notes, tasks...): what they say is looked up too
  def part_rows(data)
    return parts_of(data) if IN_PARTS.include?(@name) && data.is_a?(Hash)
    return [] unless @name == "about_record" && data.is_a?(Hash)

    data.values.grep(Hash).flat_map { |part| [part, *part.values.grep(Array).flatten.grep(Hash)] }.map { |row| row.select { |_key, value| scalar?(value) } }
  end

  # Every record inside a record, however deep, with its own plain fields
  def parts_of(value)
    case value
    when Hash then [value.select { |_key, field| scalar?(field) }, *value.values.flat_map { |field| parts_of(field) }]
    when Array then value.flat_map { |field| parts_of(field) }
    else []
    end
  end

  # Lookups whose answer is sentences: "18% below the budget of 34.94" holds figures that are in no column of their own
  def figures_in_words(rows)
    return [] unless WORDED.include?(@name)

    # Compliance writes "₹16.66 cr"; it is said as crore, so it is read as crore
    rows.flat_map { |row| row.values.grep(String).flat_map { |text| text.gsub(/(\d) cr\b/, '\1 crore').scan(/\d[\d,]*(?:\.\d+)?(?: (?:crores?|lakhs?|millions?|billions?|thousands?))?/i) } }
        .flat_map { |phrase| [phrase.delete(",").to_f, *JarvisSpokenNumber.scan(phrase).pluck(:value)] }
  end

  # "7,560 crore" is spoken, and the spoken-figure check reads that as 75,600,000,000: the KPI's value in the unit it is said in is a
  # looked-up figure too (the raw 7,560 stays beside it), and so are what it is set against and the change between them
  def kpi_scaled(row)
    return [] unless kpi?(row) && kpi_unit_kind(row) == :money

    factor = { "crore" => 10_000_000, "lakh" => 100_000, "million" => 1_000_000, "billion" => 1_000_000_000, "thousand" => 1_000 }[
      UNIT_WORDS[row["denomination"].to_s.downcase] || UNIT_WORDS[row["unit"].to_s.downcase]]
    return [] unless factor

    # A decimal column arrives from the tool as text ("11.319106"), so the number is read from either form
    KPI_AMOUNTS.filter_map { |column| (amount = JarvisAnswerTable.amount_of(row[column])) && (amount[:number] * factor).to_f }
  end

  def number_of(value)
    return value if value.is_a?(Numeric)

    # "17.11" as well as "₹1,500.00": a decimal arrives from a lookup as text, and the right answer read from it was sent back as made up
    JarvisAnswerTable.amount_of(value)&.fetch(:number)&.to_f
  end

  # What a list says beside its rows: {"rows": [...], "totals": {"INR": {"received": 88200000.0}}}
  def totals_beside(data)
    return [] unless data.is_a?(Hash) && nested_rows(data)

    inside = lambda do |value|
      case value
      when Hash then value.values.flat_map(&inside)
      when Array then value.flat_map(&inside)
      else [number_of(value)].compact
      end
    end
    inside.call(data.except("rows"))
  end

  # E161 — `server_ms` is the whole request on the server, `for_model_bytes` the size of what the model was sent back (the two numbers
  # that say whether a slow answer was the model or the payload)
  def record(outcome:, reason: nil, row_count: nil, figures: nil, duration_ms: nil, for_model: nil)
    server_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started_at) * 1000).ceil
    # With the field meanings and without the addresses: the size of what goes out, not of what the lookup gave
    for_model_bytes = as_sent(for_model).to_json.bytesize unless for_model.nil?
    JarvisLookup.create!(
      server_ms:, for_model_bytes:,
      jarvis_session: @session, entity_id: @session.entity_id, user_id: @session.user_id, turn_seq: @turn_seq, call_ref: @call_ref,
      tool_name: @name.truncate(80), args_summary: @recorded&.dig(:summary) || McpToolBridge.summarize(@args), outcome:,
      reason: reason&.to_s&.truncate(60), row_count:, figures:, duration_ms:
    )
  end

  # E5, E6, X11 — recorded as refused (the reason is a code; the words are rebuilt on a repeat)
  def refuse(reason, message)
    record(outcome: "refused", reason:)
    Result.new(for_model: message)
  end

  # E4 — the stored answer again, the tool not run and nothing counted
  def replay(lookup)
    # A reused reference with another tool answered the old lookup as if it were this one (review finding 15)
    return Result.new(for_model: "That call id was already used for #{lookup.tool_name}. Make the lookup again with a new call.") if lookup.tool_name != @name
    return Result.new(for_model: refusal_words(lookup.reason)) if lookup.outcome == "refused"

    entry = JarvisResultCache.read(@session, @call_ref)
    return Result.new(for_model: "lookup failed") if lookup.outcome == "error"
    # Rows that were found but are no longer held (12 lookups later, or after the sitting's time) are not "no rows": the
    # model said "no one is late" (review finding 10)
    return Result.new(for_model: "That result is no longer held. Look it up again before answering.") if entry.nil? && lookup.row_count.to_i.positive?

    # An Outbox call repeated by the browser did nothing the second time (E258): say so, so the model does not draft or propose it again
    note = "this call was already done; nothing was drafted or proposed again" if (JarvisOutboxTools::NAMES + JarvisDistributionTools::NAMES + JarvisPlanTools::NAMES).include?(lookup.tool_name)
    note ||= CUT_NOTE if entry && entry["truncated"]
    Result.new(for_model: { "call_ref" => @call_ref, "data" => entry ? entry["rows"] : [], "repeated" => true, "note" => note }.compact)
  end

  def refusal_words(reason)
    case reason
    when "session_limit" then JarvisLimits.lookup_refusal_message(:session_limit, @session.lookup_limit)
    when "minute_limit" then JarvisLimits.lookup_refusal_message(:minute_limit, @session.minute_limit)
    when "page_scope" then JarvisPageScope.refusal_for(@session.page_scope.to_h)
    else REASONS.fetch(reason, NOT_ALLOWED)
    end
  end

  # A screen tool draws from the cache and nothing else. A bug in a builder must not cost the user their answer: the model is told
  # nothing was drawn and the developers hear about it (lld Error Mapping).
  def screen(builder)
    result = send(builder)
    record_screen_action(result)
    result
  rescue StandardError => e
    Rails.logger.error("[JarvisToolRunner] #{@name} failed session=#{@session.id} entity=#{@session.entity_id} call_ref=#{@call_ref}: #{e.class}")
    ErrorReport.notify(e, source: "JarvisToolRunner##{@name}")
    result = Result.new(for_model: "no #{@name.delete_prefix('show_').sub('kpis', 'tiles').sub('explain_last_answer', 'evidence')} shown")
    record_screen_action(result, failed: true)
    result
  end

  # CFO review B4 — a screen action leaves a jarvis_lookups row (outcome ok = it reached the screen, refused = the server said no, error =
  # the builder broke), so "I've plotted it" can be checked against what the server really did. It takes NO slot (no take_a_slot): the
  # session's lookup limits count reads only. A browser retry of the same call_ref writes nothing twice, and a failure to record never
  # costs the user their answer.
  def record_screen_action(result, failed: false)
    return unless JarvisLookup::SCREEN_ACTIONS.include?(@name)
    return if JarvisLookup.exists?(jarvis_session_id: @session.id, call_ref: @call_ref)

    shown = result.screen_html.present? || result.navigate.present? || result.highlight.present?
    outcome = if failed
                "error"
              else
                (shown ? "ok" : "refused")
              end
    record(outcome:, reason: { "error" => "screen_error", "refused" => "not_shown" }[outcome], for_model: result.for_model)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
    Rails.logger.warn("[JarvisToolRunner] screen action #{@name} not recorded session=#{@session.id}: #{e.class}")
  end

  # A screen tool that drew nothing says so first and plainly: "no table shown: …" was followed by "the table is on your
  # screen" in 15 recorded answers (owner's sessions, Dec 18-20)
  def not_shown(reason)
    Result.new(for_model: "NOTHING WAS DRAWN. Do not say a table, chart or figures are on screen. Reason: #{reason}")
  end

  # H5, E7, E8, E9, X14 — the model sends a lookup's call_ref, column names and a title; nothing else reaches the screen.
  # H101, H102, X101–X103 — with `pivot` the same rows are laid out as a comparison (JarvisPivot).
  def show_table
    reference = @args["call_ref"].to_s
    # The model sees each amount twice, `due_amount` and the words to say it, `due_amount_spoken`, and sometimes asks the table for the
    # words. The table shows the amount itself: a `_spoken` column is its money column (owner, Dec 19, 2026: "Outstanding remittances?"
    # showed investors with no amounts, because due_amount_spoken was dropped as an unknown column).
    columns = Array(@args["columns"]).map { |column| column.to_s.delete_suffix("_spoken") }.uniq
    pivot = @args["pivot"].is_a?(Hash) ? @args["pivot"] : nil
    table = JarvisAnswerTable.render(session: @session, call_ref: reference, columns: columns, title: @args["title"], pivot: pivot, only: @args["only"])
    return not_shown(UNKNOWN_REFERENCE) unless table
    return not_shown(table[:refusal]) if table[:refusal]

    note = table[:dropped_columns].map { |column| "#{column} not available" } + table[:empty_columns].map { |column| "#{column} had no values" } + table[:notes]
    return not_shown(note.join("; ")) if table[:html].nil?

    JarvisScreenSnapshot.add(@session, @turn_seq, table[:snapshot])
    JarvisDrawnScreens.remember(@session, screen_ref: @call_ref, show: "table", lookup_refs: [reference], args: @args)
    # How much is on screen, so the model says no more than that ("the table holds all ten KPIs" was drawn when three were asked for)
    shown = "table shown: #{table[:shown_rows]} #{'row'.pluralize(table[:shown_rows])}"
    Result.new(for_model: [shown, *note].join("; "), screen_html: table[:html], slot: "table")
  end

  # H103, H104, E114–E118, X104–X107 — a chart of an earlier lookup; a second one in the same turn replaces the first
  def show_chart
    chart = JarvisAnswerChart.render(session: @session, call_ref: @args["call_ref"].to_s, x: @args["x"], y: @args["y"], series: @args["series"],
                                     kind: @args["kind"], title: @args["title"], turn_seq: @turn_seq, currency: @args["currency"], only: @args["only"])
    return not_shown(UNKNOWN_REFERENCE) unless chart
    return not_shown(chart[:refusal]) if chart[:refusal]

    JarvisScreenSnapshot.add(@session, @turn_seq, chart[:snapshot], replace_chart: chart[:replace])
    JarvisDrawnScreens.remember(@session, screen_ref: @call_ref, show: "chart", lookup_refs: [@args["call_ref"].to_s], args: @args)
    word = "#{chart[:replace] ? 'chart replaced' : 'chart shown'}: #{chart[:drawn]}"
    Result.new(for_model: [word, *chart[:notes]].join("; "), screen_html: chart[:html], slot: "chart", replace_chart: chart[:replace])
  end

  # H105, E119–E122, X107 — up to four tiles, each read from a cached lookup by the server
  def show_kpis
    tiles = JarvisKpiTiles.render(session: @session, items: @args["items"])
    return not_shown(tiles[:notes].join("; ")) if tiles[:html].nil?

    JarvisScreenSnapshot.add(@session, @turn_seq, tiles[:snapshot])
    tile_refs = Array(@args["items"]).grep(Hash).map { |item| item.stringify_keys["call_ref"].to_s }
    JarvisDrawnScreens.remember(@session, screen_ref: @call_ref, show: "tiles", lookup_refs: tile_refs, args: @args)
    Result.new(for_model: ["tiles shown", *tiles[:notes]].join("; "), screen_html: tiles[:html], slot: "tiles")
  end

  # add-jarvis-wow H409, E418, E419, X405 — copies the sitting's shown answers (or the ones named) into a deck (JarvisDeckBuilder); the panel gets a link to
  # the deck page, where the person reviews it before any download. The model is told counts, never slide figures.
  def build_deck
    built = JarvisDeckBuilder.call(session: @session, slides: @args["slides"], caption: @args["caption"])
    return Result.new(for_model: built[:refusal]) if built[:refusal]

    deck = built[:deck]
    html = ApplicationController.render(partial: "jarvis_decks/ready_link", formats: [:html], locals: { deck: })
    Result.new(for_model: ["deck ready: #{deck.slides.size} slides, a draft for review", *built[:notes]].join("; "), screen_html: html, slot: "table")
  end

  # H117, E175 — "how do you know": the lookups the server recorded for the previous turn, as a card. Not a lookup itself: it takes no
  # slot from the session's allowance and leaves no row of its own.
  def explain_last_answer
    evidence = JarvisEvidence.render(session: @session, turn_seq: @turn_seq)
    return Result.new(for_model: evidence[:refusal]) if evidence[:refusal]

    Result.new(for_model: "evidence shown", screen_html: evidence[:html], slot: "table")
  end

  # ---- Deep dive (add-jarvis-slow-brain, owner decision 2026-12-18) -------------------------------------------------------------

  # The session's gate is asked again by the controller before this runs, so a firm that switched Jarvis off gets nothing here
  def deep_tool(handler)
    send(handler)
  rescue StandardError => e
    Rails.logger.error("[JarvisToolRunner] #{@name} failed session=#{@session.id} entity=#{@session.entity_id}: #{e.class}")
    ErrorReport.notify(e, source: "JarvisToolRunner##{@name}")
    Result.new(for_model: "that did not work")
  end

  # "Dig into this": offers the dive (the card appears); the user must still say yes
  def deep_answer
    text = @args["question"].to_s.squish
    problem = JarvisRouter.refusal(text)
    return Result.new(for_model: problem) if problem

    refusal = JarvisDeepRun.refusal_for(@session.user)
    return Result.new(for_model: refusal.message) if refusal

    route = JarvisRouter::Route.new(type: "C", source: "user", playbook: nil)
    offer = JarvisDeepOffer.open_for!(session: @session, turn_seq: @turn_seq, text: text, route: route)
    Result.new(for_model: "Offer #{offer.id} is on screen. Say: #{JarvisDeepOffer::PROMPT} Wait for the user to agree.",
               screen_html: JarvisDeepBroadcast.html_for(offer), slot: "deep")
  end

  # Jarvis reviews: "review Call 4". Starts a review run for a record the user can see; the pack, the one Flash call and the checks run in the
  # background (JarvisReviewRunner). The model is told it started, never a figure. Nothing is asked of the user first: a review only reads.
  def start_review
    kind = @args["kind"].to_s
    return Result.new(for_model: "To write a note or summary, call write_note.") if kind == "note"
    return Result.new(for_model: "I can't review that kind of record.") unless JarvisReviewPack::KINDS.include?(kind)
    return Result.new(for_model: JarvisReviewPack::NOT_YET) unless JarvisReviewPack::BUILT.include?(kind)

    return Result.new(for_model: "I need the id of the record to review.") if @args["id"].blank? && kind != "kpi_comparison"

    # Found through the user's own Pundit scope: another firm's record, or one they cannot see, reads as missing
    subject = JarvisReviewPack.subject(kind: kind, id: @args["id"], user: @session.user)
    return Result.new(for_model: "I can't find that #{kind == 'kpi_comparison' ? 'KPI comparison' : kind.humanize.downcase} in your account.") unless subject

    run = JarvisDeepRun.start!(user: @session.user, session: @session, turn_seq: @turn_seq, text: "Review of #{subject}".truncate(500), source: "user",
                               profile: :review, page_ref: { "review" => { "kind" => kind, "id" => @args["id"].to_i, "kpis" => Array(@args["kpis"]).map { |name| name.to_s.first(80) }.first(6) } })
    return Result.new(for_model: run.message) if run.is_a?(JarvisDeepRun::Refusal)

    # Reloaded: the job may already have moved the run on (the queue is inline in tests, and fast in a quiet minute)
    run.reload
    JarvisDeepBroadcast.replace(run)
    Result.new(for_model: "Review started. It takes a minute or two and appears on screen as a card. Say only that it started.",
               screen_html: JarvisDeepBroadcast.html_for(run), slot: "deep")
  end

  # "Write a note on the KPI performance for investors": a draft written from this sitting's own lookups (JarvisReviewPack::Note). With no lookup in
  # the sitting the model is told to look things up first. The model is told it started, never a figure; nothing is sent anywhere.
  def write_note
    audience = JarvisReviewPack::Note.audience_of(@args["audience"])
    about = @args["about"].to_s.squish.truncate(120)
    return Result.new(for_model: "Say who the note is for: investors, or internal for the IC or the team.") unless audience

    unusable = JarvisReviewPack::Note.unusable_reason(@session, audience)
    return Result.new(for_model: unusable) if unusable

    run = JarvisDeepRun.start!(user: @session.user, session: @session, turn_seq: @turn_seq, source: "user", profile: :review,
                               text: "Note on #{about.presence || 'these answers'} for #{audience}".truncate(500),
                               page_ref: { "review" => { "kind" => "note", "about" => about, "audience" => audience } })
    return Result.new(for_model: run.message) if run.is_a?(JarvisDeepRun::Refusal)

    run.reload
    JarvisDeepBroadcast.replace(run)
    Result.new(for_model: "Note started. It takes a minute or two and appears on screen as a card, marked as a draft. Say only that it started.",
               screen_html: JarvisDeepBroadcast.html_for(run), slot: "deep")
  end

  # A spoken yes, checked against the open offer: a stray yes with no offer does nothing
  def approve_deep_dive
    outcome = JarvisDeepDive.approve_spoken(session: @session, offer_id: @args["offer_id"])
    html = outcome.record && JarvisDeepBroadcast.html_for(outcome.record)
    Result.new(for_model: outcome.message, screen_html: html, slot: ("deep" if html))
  end

  def cancel_deep_dive
    outcome = JarvisDeepDive.cancel(user: @session.user)
    html = outcome.record && JarvisDeepBroadcast.html_for(outcome.record)
    Result.new(for_model: outcome.message, screen_html: html, slot: ("deep" if html))
  end

  # ---- add-jarvis-wow phase 5: ghost navigation (D71–D73) ------------------------------------------------------------------------

  def ghost_tool(handler)
    send(handler)
  rescue StandardError => e
    Rails.logger.error("[JarvisToolRunner] #{@name} failed session=#{@session.id} entity=#{@session.entity_id}: #{e.class}")
    ErrorReport.notify(e, source: "JarvisToolRunner##{@name}")
    Result.new(for_model: "that did not work")
  end

  # H415 — where the user is now, as the panel last reported it (re-checked as the user)
  def current_page
    Result.new(for_model: JarvisPageContext.current_words(@session))
  end

  # H413, E428, X411, X413, X414 — opens a record the conversation already read, only if the user may see it (JarvisNavigation)
  def navigate_to
    outcome = JarvisNavigation.call(session: @session, type: @args["type"], id: @args["id"])
    # B4 — recorded as a screen action, never as a read
    if outcome.refusal
      refused = Result.new(for_model: outcome.refusal)
      record_screen_action(refused)
      return refused
    end

    # A new tab on every surface: the page Jarvis is on stays where it is, so the page context does not move with it
    result = Result.new(for_model: "Opening #{outcome.label.to_json} in a new tab; this conversation carries on here.", navigate: outcome.path,
                        navigate_label: outcome.label)
    record_screen_action(result)
    result
  end

  # H414, E429, X415 — a key from config/jarvis_highlights.yml for the page the user is on
  def highlight
    key, words = JarvisHighlights.check(@session, @args["key"])
    result = key ? Result.new(for_model: "Pointing at it on the screen.", highlight: key) : Result.new(for_model: words)
    record_screen_action(result)
    result
  end
end
