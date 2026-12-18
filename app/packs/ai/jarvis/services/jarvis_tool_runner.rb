# frozen_string_literal: true

# Runs one tool call the browser relays for an open session of the signed-in user (design card ④).
#
#   show_table          → the answer table from an earlier lookup (JarvisAnswerTable); not a lookup, not counted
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
  # Fixed reason codes stored on a lookup row (the row keeps no free text)
  REASONS = { "not_allowed" => NOT_ALLOWED }.freeze

  Result = Struct.new(:for_model, :screen_html, keyword_init: true)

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
  end

  def call
    return show_table if @name == "show_table"

    existing = JarvisLookup.find_by(jarvis_session_id: @session.id, call_ref: @call_ref)
    return replay(existing) if existing

    tools = JarvisToolAllowlist.tools_for(user: @session.user, entity: @session.entity, recorder: recorder)
    tool = tools[@name]
    # X11 — not on the list, or not offered to this user: nothing is run
    return refuse("not_allowed", NOT_ALLOWED) unless tool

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
    duration = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    data = parse(raw)
    # A refusal is an {"error": …} object, or a plain sentence such as "Fund not found or access denied" (get_ tools)
    error = data.is_a?(Hash) ? data["error"] : (data.is_a?(String) && data)
    rows = error ? [] : rows_of(data)
    fetched_at = Time.current
    store_rows(rows, fetched_at) if rows.any?
    record(outcome: error ? "error" : "ok", reason: error ? @recorded[:reason] : nil, row_count: error ? nil : rows.size,
           figures: error ? nil : figures_of(rows), duration_ms: duration)
    Result.new(for_model: error ? error.to_s : { "call_ref" => @call_ref, "data" => data })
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
    JarvisResultCache.write(@session, @call_ref, {
                              tool: @name, args: @args, columns: rows.first.keys, rows: rows.first(JarvisResultCache::MAX_ROWS), total: rows.size,
                              fetched_at: fetched_at.iso8601
                            })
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

  def record(outcome:, reason: nil, row_count: nil, figures: nil, duration_ms: nil)
    JarvisLookup.create!(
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

    Result.new(for_model: { "call_ref" => @call_ref, "data" => entry ? entry["rows"] : [], "repeated" => true })
  end

  def refusal_words(reason)
    case reason
    when "session_limit" then JarvisLimits.lookup_refusal_message(:session_limit, @session.lookup_limit)
    when "minute_limit" then JarvisLimits.lookup_refusal_message(:minute_limit, @session.minute_limit)
    else REASONS.fetch(reason, NOT_ALLOWED)
    end
  end

  # H5, E7, E8, E9, X14 — the model sends a lookup's call_ref, column names and a title; nothing else reaches the screen
  def show_table
    reference = @args["call_ref"].to_s
    columns = Array(@args["columns"]).map(&:to_s)
    table = JarvisAnswerTable.render(session: @session, call_ref: reference, columns: columns, title: @args["title"])
    return Result.new(for_model: UNKNOWN_REFERENCE) unless table

    note = table[:dropped_columns].map { |column| "#{column} not available" } + table[:empty_columns].map { |column| "#{column} had no values" }
    return Result.new(for_model: "no table shown: #{note.join('; ')}") if table[:html].nil?

    Result.new(for_model: note.empty? ? "table shown" : "table shown; #{note.join('; ')}", screen_html: table[:html])
  end
end
