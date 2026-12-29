# frozen_string_literal: true

# Narrows a cached lookup to the rows a table or chart is to show: only: [{ column: "name", values: ["Revenue", "EBITDA", "PAT"] }].
#
# Why (Dec 21, 2026): "plot only revenue, EBITDA and PAT" drew all ten KPIs of the lookup, orders and store counts included, while Jarvis
# said it had plotted the three. There was no way to say "these rows"; now the server picks them, and the model is told what it got.
#
# Column names are matched against the entry's own columns (never sent to a record), and a value nobody has is named, not ignored.
module JarvisRowPick
  Picked = Struct.new(:entry, :refusal, :notes, keyword_init: true)

  module_function

  # @param entry [Hash] a JarvisResultCache entry (string keys)
  # @param only [Array<Hash>, Hash, nil]
  # @return [Picked] the entry with fewer rows and "picked" words for the header, or a refusal in words for the model
  def call(entry, only)
    conditions = conditions_from(entry, only)
    return Picked.new(entry:, notes: []) if conditions.empty?

    notes = []
    rows = entry["rows"]
    conditions.each do |condition|
      column = condition["column"].to_s.delete_suffix("_spoken")
      wanted = Array(condition["values"]).map(&:to_s).compact_blank
      return Picked.new(refusal: "only: #{column.presence || 'no column'} not available. Columns: #{entry['columns'].join(', ')}") if entry["columns"].exclude?(column)
      return Picked.new(refusal: "only needs the values of #{column} to keep") if wanted.empty?

      # value => what it picks. "EBITDA" is EBITDA, not EBITDA margin as well: the start of a name counts only when no name is exactly that
      picks = wanted.index_with { |value| picked_by(entry["rows"], column, value) }
      # The words of the question may name nothing in the lookup: say which, and what there is
      missing = wanted.select { |value| picks[value].empty? }
      return Picked.new(refusal: "no row has #{column} #{missing.join(', ')}. It has: #{known(entry, column)}") if missing.size == wanted.size

      notes << "#{missing.join(', ')} not in this lookup" if missing.any?
      keep = picks.values.flatten.uniq
      rows = rows.select { |row| keep.include?(row[column].to_s) }
    end
    return Picked.new(refusal: "no row matches all of those conditions") if rows.empty?

    words = conditions.map { |condition| Array(condition["values"]).join(", ") }.join(" · ")
    Picked.new(entry: entry.merge("rows" => rows, "total" => rows.size, "picked" => words), notes:)
  end

  # A bare list of words, ["EBITDA"], is taken as the column that has them. Ignored, the whole lookup was drawn as if it had been narrowed
  def conditions_from(entry, only)
    return [only.stringify_keys] if only.is_a?(Hash)

    words, conditions = Array(only).partition { |one| one.is_a?(String) }
    conditions = conditions.grep(Hash).map(&:stringify_keys)
    return conditions if words.empty?

    column = %w[name portfolio_company as_of as_of_date].find { |one| entry["columns"].include?(one) && words.any? { |word| picked_by(entry["rows"], one, word).any? } }
    conditions << { "column" => column || "name", "values" => words }
  end

  # @return [Array<String>] the column's values this one names
  def picked_by(rows, column, value)
    stored = rows.pluck(column).uniq
    exact = stored.select { |one| exactly?(one, value) }
    (exact.presence || stored.select { |one| same?(one, value) }).map(&:to_s)
  end

  # The value as stored or as drawn: 2026-09-30 is "30/09/2026", whichever of the two the row holds
  def exactly?(stored, value)
    [stored.to_s, JarvisAnswerTable.cell(stored).to_s, JarvisAnswerTable.cell(value).to_s].then { |text, drawn, asked| text.casecmp?(value) || drawn.casecmp?(value) || text.casecmp?(asked) }
  end

  # "Kirana" picks "Kirana Fresh Retail Pvt Ltd": also the start of a name
  def same?(stored, value)
    exactly?(stored, value) || (value.length >= 4 && value.match?(/[a-z]/i) && stored.to_s.downcase.start_with?("#{value.downcase} "))
  end

  def known(entry, column) = entry["rows"].filter_map { |row| row[column].presence&.to_s }.uniq.first(20).join(", ")
end
