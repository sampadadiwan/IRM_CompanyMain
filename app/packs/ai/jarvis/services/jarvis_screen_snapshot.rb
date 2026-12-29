# frozen_string_literal: true

# What Jarvis put on screen during a turn, kept as data so Jarvis activity can show it later exactly as it was (owner, 2026-12-18:
# "a review must show what Jarvis actually showed", not a re-run that could differ or run as a colleague).
#
# The screen tools (JarvisToolRunner) hand the locals they just drew the partial from. They are kept server-side, in Redis, under
# (session, turn_seq) until the browser reports the turn (JarvisTurnsController#create), which attaches them to the turn's own
# row (jarvis_turns.screen_snapshot). The browser's report never supplies the snapshot (design R6): its text is untrusted.
#
# Data, not HTML: the partials draw it again and ERB escapes every value. Bounded: a table keeps its 50 shown rows plus the "and N
# more" count; a turn's snapshot is at most MAX_BYTES of JSON, trimming rows (and noting it) before dropping an item.
#
# @see openspec/changes/add-jarvis-console/business-rules.md (H160+, E200+, X150+)
module JarvisScreenSnapshot
  MAX_BYTES = 64 * 1024
  PARTIALS = { "table" => JarvisAnswerTable::PARTIAL, "pivot" => JarvisPivot::PARTIAL, "chart" => JarvisAnswerChart::PARTIAL,
               "tiles" => JarvisKpiTiles::PARTIAL, "brief" => "jarvis/brief_card" }.freeze
  # Words for the toggle in Jarvis activity
  TABLE_KINDS = %w[table pivot].freeze
  LABELS = { "table" => "table", "pivot" => "comparison", "chart" => "chart", "tiles" => "figures", "brief" => "brief" }.freeze

  module_function

  # Keeps one drawn screen for the turn. A second chart in a turn replaces the first, as it does on the panel (E118).
  # @param snapshot [Hash] { kind:, locals: } from a screen tool
  def add(session, turn_seq, snapshot, replace_chart: false)
    return unless snapshot && PARTIALS.key?(snapshot[:kind])

    item = JSON.parse({ "kind" => snapshot[:kind], "locals" => snapshot[:locals] }.to_json)
    items = pending(session, turn_seq)
    if replace_chart && item["kind"] == "chart"
      old = items.rfind { |earlier| earlier["kind"] == "chart" }
      items.delete(old) if old
    end
    write(session, turn_seq, fit(items + [item]))
  rescue Redis::BaseError => e
    # A snapshot is a review aid: losing one must never cost the user their answer
    Rails.logger.warn("[JarvisScreenSnapshot] add skipped session=#{session.id}: #{e.class} #{e.message}")
  end

  # @return [Array<Hash>] what the turn drew so far, [] when nothing
  def pending(session, turn_seq)
    raw = JarvisLimits.redis.get(key(session, turn_seq))
    raw ? JSON.parse(raw) : []
  rescue Redis::BaseError, JSON::ParserError
    []
  end

  # The value for jarvis_turns.screen_snapshot, nil when the turn drew nothing
  def for_turn(session, turn_seq)
    items = pending(session, turn_seq)
    items.empty? ? nil : { "items" => items }
  end

  # @return [Array(String, Hash)] the partial and its locals for one stored item
  def partial_for(item, dom_id)
    # The partials index their locals with symbols (tiles, comparison rows) or with the column's own string (labels): only what
    # they read by symbol is converted back
    locals = item["locals"].symbolize_keys
    locals[:body] = locals[:body].map(&:deep_symbolize_keys) if locals[:body]
    locals[:totals] = locals[:totals].deep_symbolize_keys if item["kind"] == "pivot" && locals[:totals]
    locals[:tiles] = locals[:tiles].map(&:symbolize_keys) if locals[:tiles]
    # The chart partial names its collapse by turn_seq; many charts share one page here, so each gets its own id
    locals[:turn_seq] = dom_id if item["kind"] == "chart"
    # The brief as it was then: no Ask next or PDF link, which would build today's brief, not the one Jarvis gave
    locals[:history] = true if item["kind"] == "brief"
    [PARTIALS.fetch(item["kind"]), locals]
  end

  def key(session, turn_seq) = "jarvis:snapshot:#{session.id}:#{turn_seq.to_i}"

  def write(session, turn_seq, items)
    ttl = [(session.expires_at - Time.current).ceil, 1].max + 120 # the last turn is reported up to a minute after the sitting ends
    JarvisLimits.redis.set(key(session, turn_seq), items.to_json, ex: ttl)
  end

  # Under MAX_BYTES: halve the rows of the longest table until it fits (the "and N more" count grows with them), else drop the newest
  def fit(items)
    items = items.map(&:dup)
    while items.to_json.bytesize > MAX_BYTES
      table = items.select { |item| TABLE_KINDS.include?(item["kind"]) }.max_by { |item| item["locals"].to_json.bytesize }
      rows_key = table && (table["kind"] == "table" ? "rows" : "body")
      rows = rows_key && table["locals"][rows_key]
      if rows && rows.size > 1
        keep = rows.size / 2
        table["locals"] = table["locals"].merge(rows_key => rows.first(keep), "more" => table["locals"]["more"].to_i + rows.size - keep)
      else
        items.pop
        break if items.empty?
      end
    end
    items
  end
end
