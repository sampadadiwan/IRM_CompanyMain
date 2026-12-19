# frozen_string_literal: true

# Runs one tool call the browser relays for an open session of the signed-in user (design card ④).
#
#   show_table          → the answer table (or, with `pivot`, a comparison) from an earlier lookup (JarvisAnswerTable, JarvisPivot)
#   show_chart          → a chart from an earlier lookup (JarvisAnswerChart)
#   show_kpis           → up to four headline figures from earlier lookups (JarvisKpiTiles)
#                         none of the three is a lookup: not counted, nothing recorded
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
  # E127 — above this many rows no `_spoken` fields are added (the payload would grow with the rows); the summary totals always are
  MAX_SPOKEN_ROWS = 50
  # Fixed reason codes stored on a lookup row (the row keeps no free text)
  REASONS = { "not_allowed" => NOT_ALLOWED }.freeze

  # slot: which part of the panel the screen_html belongs in (table, chart, tiles); replace_chart: this chart replaces one already drawn this turn
  # navigate / highlight (add-jarvis-wow phase 5): a path the server built, or a key from its own list; the panel acts on them
  Result = Struct.new(:for_model, :screen_html, :slot, :replace_chart, :navigate, :highlight, keyword_init: true)
  SCREEN_TOOLS = { "show_table" => :show_table, "show_chart" => :show_chart, "show_kpis" => :show_kpis, "build_deck" => :build_deck,
                   "explain_last_answer" => :explain_last_answer }.freeze
  # add-jarvis-slow-brain: asking for, agreeing to and stopping a deep dive. Not lookups: nothing is counted and no lookup row is written.
  DEEP_TOOLS = { "deep_answer" => :deep_answer, "approve_deep_dive" => :approve_deep_dive, "cancel_deep_dive" => :cancel_deep_dive,
                 "start_review" => :start_review }.freeze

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

  def call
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

    # An argument the lookup cannot use is answered at once and costs the session nothing
    problem = tool.respond_to?(:check) && tool.check(@args)
    return refuse_arguments(problem) if problem

    limit = take_a_slot
    return refuse(limit.first == :session_limit ? "session_limit" : "minute_limit", JarvisLimits.lookup_refusal_message(*limit)) unless limit == true

    run(tool)
  rescue ActiveRecord::RecordNotUnique
    # Two relays of one call_ref raced: the first to commit wins, the other repeats its answer (E4)
    replay(JarvisLookup.find_by!(jarvis_session_id: @session.id, call_ref: @call_ref))
  end

  private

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
    data = parse(raw)
    # A refusal is an {"error": …} object, or a plain sentence such as "Fund not found or access denied" (get_ tools)
    error = data.is_a?(Hash) ? data["error"] : (data.is_a?(String) && data)
    rows = error ? [] : rows_of(data)
    fetched_at = Time.current
    store_rows(rows, fetched_at) if rows.any?
    for_model = error ? error.to_s : for_model_of(data)
    record(outcome: error ? "error" : "ok", reason: error ? @recorded[:reason] : nil, row_count: error ? nil : rows.size,
           figures: error ? nil : figures_of(rows), duration_ms: duration, for_model:)
    Result.new(for_model:)
  end

  def own_tool?(tool)
    [JarvisLookupTools::Tool, JarvisOutboxTools::Tool, JarvisBriefingTool::Tool].any? { |type| tool.is_a?(type) }
  end

  # A lookup Jarvis answers itself: the tool says what the model hears and which rows the table draws from
  def run_own(raw, started)
    duration = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    rows = raw["rows"]
    store_rows(rows, Time.current) if rows.any?
    for_model = raw["words"] || for_model_of(raw["data"])
    # read_briefing (D65, E412): the model hears the first few lines and that the rest are on screen
    for_model = for_model.merge("more" => raw["more"]) if raw["more"] && for_model.is_a?(Hash)
    record(outcome: "ok", row_count: rows.size, figures: figures_of(rows), duration_ms: duration, for_model:)
    Result.new(for_model: for_model, screen_html: raw["screen_html"], slot: raw["slot"])
  end

  def refuse_arguments(problem)
    record(outcome: "error", reason: "invalid_arguments")
    Result.new(for_model: problem)
  end

  # H108, E123–E127 — the exact figures plus the words to SPEAK them in the firm's style: a `<column>_spoken` next to each money value
  # (only while a result is small enough to read out) and, always, a summary with each money column's total
  def for_model_of(data)
    rules = spoken_rules
    list = (data.is_a?(Array) ? data : [data]).grep(Hash)
    spoken = data
    if data.is_a?(Array)
      spoken = data.map { |row| row.is_a?(Hash) ? with_spoken_fields(row, rules) : row } if list.size <= MAX_SPOKEN_ROWS
    elsif data.is_a?(Hash)
      spoken = with_spoken_fields(data, rules)
    end
    { "call_ref" => @call_ref, "data" => spoken, "summary" => { "row_count" => list.size, "totals" => spoken_totals(list, rules) } }
  end

  def spoken_rules = JarvisHouseRule.for_session(@session)

  def money_of(value)
    match = value.is_a?(String) && JarvisAnswerTable::MONEY.match(value)
    currency = match && JarvisAnswerTable.currency_for(match[:prefix])
    currency ? [BigDecimal(match[:number].delete(",")), currency, match[:prefix]] : nil
  end

  def with_spoken_fields(row, rules)
    row.each_with_object({}) do |(key, value), out|
      out[key] = value
      amount, currency = money_of(value)
      out["#{key}_spoken"] = JarvisSpokenMoney.say(amount, currency, style: rules.amount_style, decimals: rules.spoken_decimals) if amount
    end
  end

  # { "due_amount" => { "value" => "₹4,20,00,000.00", "spoken" => "4.2 crore rupees" } } for every column that is money throughout
  def spoken_totals(list, rules)
    list.flat_map(&:keys).uniq.each_with_object({}) do |column, totals|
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

  # A list tool answers an array of rows; a get tool or an aggregate answers one object (a single row of its scalars)
  def rows_of(data)
    list = data.is_a?(Array) ? data : [data]
    list.filter_map { |row| row.is_a?(Hash) ? row.select { |_key, value| scalar?(value) } : nil }
  end

  def scalar?(value)
    value.nil? || [String, Numeric, true, false].any? { |type| type === value } # rubocop:disable Style/CaseEquality
  end

  def store_rows(rows, fetched_at)
    # page_scope: the label of the record the server limited this lookup to (the table header says "This page: Fund 1")
    JarvisResultCache.write(@session, @call_ref, {
      tool: @name, args: @args, columns: rows.first.keys, rows: rows, total: rows.size,
      fetched_at: fetched_at.iso8601, page_scope: @scope_label
    }.compact)
  end

  # The numbers the answer carried (for the spoken-figure check, phase 3): the row count, each money column's total, then the
  # individual numbers, at most 100
  def figures_of(rows)
    numbers = [rows.size]
    rows.first.to_h.each_key do |column|
      total = JarvisAnswerTable.money_total(rows.pluck(column))
      numbers << BigDecimal(total.gsub(/[^\d.-]/, "")).to_f if total
    end
    rows.each do |row|
      row.each_value do |value|
        number = number_of(value)
        numbers << number if number
      end
    end
    numbers.uniq.first(MAX_FIGURES)
  end

  def number_of(value)
    return value if value.is_a?(Numeric)

    match = JarvisAnswerTable::MONEY.match(value.to_s)
    match && BigDecimal(match[:number].delete(",")).to_f
  end

  # E161 — `server_ms` is the whole request on the server, `for_model_bytes` the size of what the model was sent back (the two numbers
  # that say whether a slow answer was the model or the payload)
  def record(outcome:, reason: nil, row_count: nil, figures: nil, duration_ms: nil, for_model: nil)
    server_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started_at) * 1000).ceil
    JarvisLookup.create!(
      server_ms:, for_model_bytes: for_model&.to_json&.bytesize,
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
    return Result.new(for_model: refusal_words(lookup.reason)) if lookup.outcome == "refused"

    entry = JarvisResultCache.read(@session, @call_ref)
    return Result.new(for_model: "lookup failed") if lookup.outcome == "error"

    # An Outbox call repeated by the browser did nothing the second time (E258): say so, so the model does not draft or propose it again
    note = "this call was already done; nothing was drafted or proposed again" if JarvisOutboxTools::NAMES.include?(lookup.tool_name)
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
    send(builder)
  rescue StandardError => e
    Rails.logger.error("[JarvisToolRunner] #{@name} failed session=#{@session.id} entity=#{@session.entity_id} call_ref=#{@call_ref}: #{e.class}")
    ErrorReport.notify(e, source: "JarvisToolRunner##{@name}")
    Result.new(for_model: "no #{@name.delete_prefix('show_').sub('kpis', 'tiles').sub('explain_last_answer', 'evidence')} shown")
  end

  # H5, E7, E8, E9, X14 — the model sends a lookup's call_ref, column names and a title; nothing else reaches the screen.
  # H101, H102, X101–X103 — with `pivot` the same rows are laid out as a comparison (JarvisPivot).
  def show_table
    reference = @args["call_ref"].to_s
    columns = Array(@args["columns"]).map(&:to_s)
    pivot = @args["pivot"].is_a?(Hash) ? @args["pivot"] : nil
    table = JarvisAnswerTable.render(session: @session, call_ref: reference, columns: columns, title: @args["title"], pivot: pivot)
    return Result.new(for_model: UNKNOWN_REFERENCE) unless table
    return Result.new(for_model: table[:refusal]) if table[:refusal]

    note = table[:dropped_columns].map { |column| "#{column} not available" } + table[:empty_columns].map { |column| "#{column} had no values" } + table[:notes]
    return Result.new(for_model: "no table shown: #{note.join('; ')}") if table[:html].nil?

    JarvisScreenSnapshot.add(@session, @turn_seq, table[:snapshot])
    JarvisDrawnScreens.remember(@session, screen_ref: @call_ref, show: "table", lookup_refs: [reference], args: @args)
    Result.new(for_model: note.empty? ? "table shown" : "table shown; #{note.join('; ')}", screen_html: table[:html], slot: "table")
  end

  # H103, H104, E114–E118, X104–X107 — a chart of an earlier lookup; a second one in the same turn replaces the first
  def show_chart
    chart = JarvisAnswerChart.render(session: @session, call_ref: @args["call_ref"].to_s, x: @args["x"], y: @args["y"], series: @args["series"],
                                     kind: @args["kind"], title: @args["title"], turn_seq: @turn_seq, currency: @args["currency"])
    return Result.new(for_model: UNKNOWN_REFERENCE) unless chart
    return Result.new(for_model: chart[:refusal]) if chart[:refusal]

    JarvisScreenSnapshot.add(@session, @turn_seq, chart[:snapshot], replace_chart: chart[:replace])
    JarvisDrawnScreens.remember(@session, screen_ref: @call_ref, show: "chart", lookup_refs: [@args["call_ref"].to_s], args: @args)
    word = chart[:replace] ? "chart replaced" : "chart shown"
    Result.new(for_model: [word, *chart[:notes]].join("; "), screen_html: chart[:html], slot: "chart", replace_chart: chart[:replace])
  end

  # H105, E119–E122, X107 — up to four tiles, each read from a cached lookup by the server
  def show_kpis
    tiles = JarvisKpiTiles.render(session: @session, items: @args["items"])
    return Result.new(for_model: "no tiles shown: #{tiles[:notes].join('; ')}") if tiles[:html].nil?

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
    return Result.new(for_model: "I can't review that kind of record.") unless JarvisReviewPack::KINDS.include?(kind)
    return Result.new(for_model: JarvisReviewPack::NOT_YET) unless JarvisReviewPack::BUILT.include?(kind)

    # Found through the user's own Pundit scope: another firm's record, or one they cannot see, reads as missing
    subject = JarvisReviewPack.subject(kind: kind, id: @args["id"], user: @session.user)
    return Result.new(for_model: "I can't find that #{kind.humanize.downcase} in your account.") unless subject

    run = JarvisDeepRun.start!(user: @session.user, session: @session, turn_seq: @turn_seq, text: "Review of #{subject}".truncate(500), source: "user",
                               profile: :review, page_ref: { "review" => { "kind" => kind, "id" => @args["id"].to_i } })
    return Result.new(for_model: run.message) if run.is_a?(JarvisDeepRun::Refusal)

    # Reloaded: the job may already have moved the run on (the queue is inline in tests, and fast in a quiet minute)
    run.reload
    JarvisDeepBroadcast.replace(run)
    Result.new(for_model: "Review started. It takes a minute or two and appears on screen as a card. Say only that it started.",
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
    return Result.new(for_model: outcome.refusal) if outcome.refusal

    # The destination is the page now: a highlight that follows at once is checked against it, not the page being left
    ref = JarvisPageContext.ref_for(@session.user, page_type: outcome.type, page_id: outcome.id, page_path: outcome.path)
    JarvisPageContext.remember(@session, ref)
    Result.new(for_model: "Opening #{outcome.label.to_json} on the user's screen.", navigate: outcome.path)
  end

  # H414, E429, X415 — a key from config/jarvis_highlights.yml for the page the user is on
  def highlight
    return Result.new(for_model: JarvisNavigation.surface_refusal(@session)) unless @session.surface == "floating"

    key, words = JarvisHighlights.check(@session, @args["key"])
    return Result.new(for_model: words) unless key

    Result.new(for_model: "Pointing at it on the screen.", highlight: key)
  end
end
