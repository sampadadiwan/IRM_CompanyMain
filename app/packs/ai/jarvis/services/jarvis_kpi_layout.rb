# frozen_string_literal: true

# KPI tables over several periods always have the periods as columns, oldest first (owner, Dec 21, 2026). The server decides it, not the
# model: whether show_table came with plain columns, with a comparison laid out the other way round, or the lookup drew its own table.
#
#   KPI                  31/12/2025   31/03/2026   30/06/2026   30/09/2026
#   Revenue (crores)          92.63        87.58        85.53        96.63
#   EBITDA (crores)            4.73         3.96         3.65         5.42
#
# The unit moves into the row's label, since the one `unit` column of the list has no place here. A budget, or the figure a year earlier,
# gets rows of its own under the KPI. One period only is left as a list: there is nothing to put across.
module JarvisKpiLayout
  TOOLS = %w[list_portfolio_kpis compare_portfolio_kpis].freeze
  # Columns that say which figure a row is; anything else asked for could be what goes in the cells
  LABELS = %w[portfolio_company name standard_kpi_name as_of as_of_date period unit currency denomination data_type].freeze
  # The comparison itself. Asked for one of these, the cells hold the figures and the table's own Change column holds the rest: the change was
  # printed under both dates, with "Change 0.0" beside it
  COMPARISON = %w[change change_amount change_unit change_per_month compared_value compared_with compared_as_of compared_as_of_date growth_per_year growth_per_year_since rank note
                  status].freeze
  NOTE_MAX = 140
  COMPARED = { "budget" => "budget", "year_ago" => "year ago", "previous" => "previous" }.freeze

  module_function

  # @param entry [Hash] a JarvisResultCache entry (string keys)
  # @param columns [Array<String>] the columns asked for
  # @param pivot [Hash, nil] the comparison asked for
  # @return [Array(Hash, Hash)] the entry and pivot to draw: unchanged when this is not a KPI table of several periods
  def call(entry, columns, pivot)
    return [entry, pivot] unless TOOLS.include?(entry["tool"]) && (%w[name value as_of] - entry["columns"]).empty?

    entry = two_dates(entry)
    return [entry, pivot] if entry["rows"].filter_map { |row| row["as_of"].presence }.uniq.size < 2
    # Asked for a column the lookup does not have ("irr" of a revenue list): JarvisPivot refuses it and says so. Drawn here, it was the revenue
    return [entry, pivot] if pivot && unknown_value?(entry, pivot.stringify_keys["value"])

    cells = cell_column(entry, Array(columns).map(&:to_s), pivot&.stringify_keys)
    # Nothing to put in the cells ("which KPIs are there"): a list of names stays a list
    return [entry, pivot] unless cells

    rows = laid_out(entry["rows"], cells)
    labels = %w[portfolio_company name].select { |column| rows.pluck(column).uniq.size > 1 }
    # "Which KPIs are red?" found one company: without its name the table does not say whose they are. Not needed when it was asked by name
    labels |= ["portfolio_company"] if entry["args"].to_h["portfolio_company_ids"].blank? && rows.first.to_h["portfolio_company"].present?
    labels = %w[portfolio_company name] & labels if labels.include?("portfolio_company")
    labels = ["name"] if labels.empty?
    # The lookup's own change, worked out before rounding: 2.57 to 5.42 is +110.9% from the rounded figures, and Jarvis says 110.6%. Where the
    # lookup gave none (a profit that became a loss) the table gives none either
    exact = rows.select { |row| row.key?("exact_change") }.to_h { |row| [row.values_at(*labels).map(&:to_s), [row["exact_change"], row["exact_amount"]]] }
    rows = companies_a_to_z(rows) if labels.include?("portfolio_company") && !ranked?(entry)
    [entry.merge("rows" => rows, "keep_order" => true, "set_against" => rows.any? { |row| row["set_against"] }, "exact_change" => exact, "row_notes" => notes(rows, labels)),
     { "rows" => labels, "across" => "as_of", "value" => cells }]
  end

  def unknown_value?(entry, value) = value.present? && entry["columns"].exclude?(value.to_s.delete_suffix("_spoken"))

  # A comparison comes ranked, and a list may have been asked for in an order. Any other list has the companies in no order at all
  def ranked?(entry) = entry["tool"] == JarvisKpiRows::COMPARISON || entry["args"].to_h["query"].to_h["s"].present?

  # The companies by name, each with its KPIs in the order they came (Revenue, EBITDA, PAT). The index keeps the sort stable
  def companies_a_to_z(rows) = rows.each_with_index.sort_by { |row, index| [row["portfolio_company"].to_s.downcase, index] }.map(&:first)

  # Why a row has a gap, or a figure that is not final. Without it Sahaay (not approved), SkillSprout (not sent) and SwiftRoute (sold) were three
  # identical empty rows (Dec 21, 2026)
  def notes(rows, labels)
    rows.group_by { |row| row.values_at(*labels).map(&:to_s) }.filter_map do |key, same|
      waiting = same.select { |row| JarvisKpiRows.unapproved?(row) && row["value"] }.map { |row| JarvisAnswerTable.cell(row["as_of"]) }.uniq
      words = []
      words << "#{waiting.to_sentence} not approved yet." if waiting.any?
      words << "The unit looks wrong in the records." if same.any? { |row| row["unit_doubtful"] }
      # The newest period's note speaks for the row
      words << same.reject { |row| row["set_against"] }.filter_map { |row| row["note"].presence }.last
      [key, words.compact.join(" ").truncate(NOTE_MAX)] if words.compact.any?
    end.to_h
  end

  # "Against a year ago" is two periods as well: the earlier figure becomes a row of its own date, so the table reads
  # 30/09/2025 | 30/09/2026 | Change | % instead of "value" beside "compared value"
  def two_dates(entry)
    rows = entry["rows"]
    return entry if rows.filter_map { |row| row["as_of"].presence }.uniq.size != 1 || rows.none? { |row| row["compared_as_of_date"] && row["compared_with"] != "budget" }

    both = rows.flat_map do |row|
      now = row.merge("compared_with" => nil)
      next [now] unless row["compared_as_of_date"]

      # A change in points is its own amount
      amount = row["change_unit"] == "percentage points" ? row["change"] : row["change_amount"]
      [now.merge("exact_change" => row["change"], "exact_amount" => amount), now.merge("note" => nil, "as_of" => row["compared_as_of_date"], "as_of_date" => row["compared_as_of_date"], "value" => row["compared_value"])]
    end
    entry.merge("rows" => both)
  end

  # What the cells hold: the KPI's value unless another column of the lookup was asked for instead of it (its RAG status, say)
  def cell_column(entry, columns, pivot)
    asked = pivot ? [pivot["value"].to_s] : columns
    asked = asked.map { |column| column.delete_suffix("_spoken") }
    # display_value is the same figure as someone typed it, and usually blank: Meridian's cash was drawn as two empty cells (Dec 21, 2026)
    return "value" if asked.intersect?(%w[value display_value]) || (asked.intersect?(COMPARISON) && entry["tool"] == JarvisKpiRows::COMPARISON)

    other = (asked - LABELS - [JarvisAnswerTable::VIEW_LINK_COLUMN]) & entry["columns"]
    # A column with nothing in it drew thirteen blank rows
    other = other.select { |column| entry["rows"].any? { |row| row[column].present? } }
    other.first || ("value" if pivot)
  end

  def laid_out(rows, cells)
    latest = JarvisPeriodOrder.sort(rows.filter_map { |row| date_of(row) }.uniq).first.last
    # Month and quarter figures of one KPI can end on the same day: then the label says which is which
    mixed = rows.filter_map { |row| [row["name"], row["period"]] if row["period"].present? }.uniq.map(&:first).tally.select { |_name, kinds| kinds > 1 }
    units = rows.select { |row| row["unit"].present? }.group_by { |row| row["name"] }.transform_values { |same| same.pluck("unit").tally.max_by(&:last).first }

    rows.flat_map do |row|
      # Reported nothing for the period: still a row, with empty cells, so nobody disappears from the table
      unit = row["unit"].presence || units[row["name"]]
      kind = [row["name"], (row["period"] if mixed.key?(row["name"])), ("budget" if row["tag_list"].to_s.casecmp?("budget"))].compact_blank.join(" ")
      placed = row.merge("as_of" => date_of(row) || latest, "name" => cells == "value" ? with_unit(kind, unit) : kind)
      [placed, *(cells == "value" ? compared_rows(placed, kind, unit) : [])]
    end
  end

  # What the figure was set against, and the gap. The period before is already the column to the left, so only the gap is added
  def compared_rows(row, kind, unit)
    against = COMPARED[row["compared_with"].to_s]
    return [] unless against

    gap = row.merge("name" => "#{kind} vs #{against} (#{row['change_unit'] == 'percentage points' ? 'points' : '%'})", "value" => row["change"], "set_against" => true)
    return [gap] if against == "previous"

    [row.merge("name" => with_unit("#{kind} #{against}", unit), "value" => row["compared_value"], "set_against" => true), gap]
  end

  def with_unit(name, unit) = unit.blank? || unit == "number" ? name : "#{name} (#{unit})"

  # The ISO date where the row has one: it sorts the same whatever the user's date format is, and is drawn in that format
  def date_of(row) = (row["as_of_date"].presence || row["as_of"].presence)&.to_s
end
