# frozen_string_literal: true

# Up to four headline figures from lookups of the same session (design D14, card ⑥). The model never types a figure: each
# tile points at a cached lookup and says what to read from it.
#
#   pick: total  the column's money added up over ALL cached rows (not only the 50 a table shows)
#   pick: count  the lookup's full row count
#   pick: count_distinct  how many different values a column holds over all rows (investors late on several calls are one each)
#   pick: value  the one row's value, found with match: { column, equals } (several rows is refused: the model must say which)
#
# A tile that cannot be drawn becomes a note for the model, never a wrong figure. KPI values are never totalled: a column
# that is not money cannot be a total (the lookup's own header explains units differ).
#
# @see openspec/changes/add-jarvis-console/design.md (D14, card ⑥), lld.md (Method Contracts)
module JarvisKpiTiles
  PARTIAL = "jarvis/kpi_tiles"
  MAX = 4
  LABEL_MAX = 30
  PICKS = %w[total count count_distinct value].freeze
  # Only a value may pick its row. A total or count over a `match` let a tile cover other rows than the table under it
  # (owner, 2026-12-20: "Call 5" tiles from a whole-fund lookup said 2 investors over a table of 4 rows and 3 investors)
  MATCH_REFUSED = "match is only for pick value. For a total or count of some rows, look them up with that filter and use the new call_ref"
  COLORS = %w[primary success info warning].freeze
  ICONS = %w[coin list-numbers target chart-line].freeze

  module_function

  # @param items [Array<Hash>] { "label", "call_ref", "column", "pick", "match" => { "column", "equals" } }
  # @return [Hash] { html:, notes: } — html is nil when no tile could be drawn
  def render(session:, items:)
    list = Array(items).grep(Hash).map(&:stringify_keys)
    notes = []
    notes << "only #{MAX} tiles fit; #{list.size - MAX} not shown" if list.size > MAX
    tiles = []
    headers = []
    list.first(MAX).each do |item|
      tile = tile_for(session, item, notes)
      next unless tile

      tiles << tile.merge(color: COLORS[tiles.size], icon: ICONS[tiles.size])
      headers << tile[:header]
    end
    return { html: nil, notes: notes } if tiles.empty?

    locals = { tiles: tiles, headers: headers.compact_blank.uniq }
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: locals)
    { html: html, notes: notes, snapshot: { kind: "tiles", locals: locals } }
  end

  # @return [Hash, nil] { label:, amount:, header: } or nil with the reason added to notes
  def tile_for(session, item, notes)
    label = item["label"].to_s.squish.truncate(LABEL_MAX)
    name = label.presence || "A tile"
    entry = JarvisResultCache.read(session, item["call_ref"].to_s)
    return fail_note(notes, name, JarvisToolRunner::UNKNOWN_REFERENCE) unless entry

    pick = item["pick"].to_s
    return fail_note(notes, name, "pick must be total, count or value") unless PICKS.include?(pick)

    # A `_spoken` column is the words for an amount; the tile shows the amount itself (same rule as show_table)
    column = item["column"].to_s.delete_suffix("_spoken").presence
    return fail_note(notes, name, "#{column} not available") if column && entry["columns"].exclude?(column)

    return fail_note(notes, name, MATCH_REFUSED) if item["match"].present? && pick != "value"

    rows = matching_rows(entry, item["match"])
    return fail_note(notes, name, "match column not available") if rows.nil?

    amount = amount_for(pick, column, rows, entry, notes, name)
    return nil unless amount

    { label: label, amount: amount, header: JarvisAnswerTable.header(session, entry) }
  end

  # @return [Array<Hash>, nil] the cached rows after `match` (all rows without one); nil when the match column is unknown
  def matching_rows(entry, match)
    return entry["rows"] unless match.is_a?(Hash)

    match = match.stringify_keys
    return nil if entry["columns"].exclude?(match["column"].to_s)

    entry["rows"].select { |row| row[match["column"].to_s].to_s.casecmp?(match["equals"].to_s) }
  end

  def amount_for(pick, column, rows, entry, notes, name)
    case pick
    when "count"
      # An aggregate lookup holds one row of results: its count is that row's `count`, never "1 row"
      if entry.dig("args", "aggregate").present?
        return rows.first["count"].to_s if rows.one? && rows.first.key?("count")

        return fail_note(notes, name, "this lookup is a total, not a list: use pick total or value on its column")
      end
      # Matches counted over a cut list, or a cut list whose true count is not known, would be a part passed off as all
      partial = !rows.equal?(entry["rows"]) || (entry["truncated"] && entry["total"].to_i <= rows.size)
      return fail_note(notes, name, "the list is cut: use a lookup with aggregate count") if entry["cut"] && partial

      # The lookup's full count when nothing narrows it, otherwise the cached rows that match
      (rows.equal?(entry["rows"]) ? entry["total"].to_i : rows.size).to_s
    when "count_distinct"
      return fail_note(notes, name, "count_distinct needs a column") unless column
      return fail_note(notes, name, "the list is cut: use a lookup with aggregate count") if entry["cut"]

      rows.map { |row| row[column].to_s.strip }.reject(&:empty?).uniq.size.to_s
    when "total"
      return fail_note(notes, name, "total needs a column") unless column
      return fail_note(notes, name, "#{column} cannot be added up (values as at a date, or per unit): use value") unless JarvisAnswerTable.additive?(entry["tool"], column)
      return fail_note(notes, name, "the list is cut: use a lookup with aggregate sum") if entry["cut"]

      total = JarvisAnswerTable.money_total(rows.pluck(column))
      return fail_note(notes, name, "#{column} is not money: use count or value") unless total

      total
    else
      value_of(column, rows, notes, name)
    end
  end

  def value_of(column, rows, notes, name)
    return fail_note(notes, name, "value needs a column") unless column
    return fail_note(notes, name, "matched #{rows.size} rows, pick total or count") if rows.size > 1
    return fail_note(notes, name, "matched no rows") if rows.empty?

    JarvisAnswerTable.cell(rows.first[column])
  end

  # Adds "<label>: <reason>" for the model and answers nil so the caller skips the tile
  def fail_note(notes, name, reason)
    notes << "#{name}: #{reason}"
    nil
  end
end
