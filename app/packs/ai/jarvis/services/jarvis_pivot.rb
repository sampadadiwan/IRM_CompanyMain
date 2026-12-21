# frozen_string_literal: true

# Lays one lookup's cached rows out as a comparison: row labels down the side, one column per period (or call, or any
# "across" value), a Change and % column when exactly two are compared, a Total row for money (design D10, card ⑥).
#
#   show_table(call_ref, pivot: { rows: ["portfolio_company"], across: "as_of", value: "value" })
#
#   Company        31/03/2026   30/06/2026   Change   %
#   Saffron Foods        42.0         47.5     +5.5   +13.1%
#
# Every figure comes from the cache entry (rows the lookup returned for the user), never from what the model says. A cell
# that two cached rows land in is shown as "n values" and named to the model: nothing is summed or picked silently. Column
# names are matched against the entry's own column list with Array#-, never sent to a record (Security item 13).
#
# @see openspec/changes/add-jarvis-console/design.md (D10, D11, card ⑥), lld.md (Algorithms "Pivot")
module JarvisPivot
  PARTIAL = "jarvis/pivot_table"
  MAX_ACROSS = 12
  MAX_ROWS = JarvisAnswerTable::MAX_SHOWN_ROWS
  MALFORMED = "pivot needs 1 or 2 row columns, an across column different from them, and a value column"
  NO_VALUE = "—"
  LABEL_JOIN = " · "
  DUPLICATE_HINT = "narrow the lookup (e.g. by period)"

  module_function

  # @param entry [Hash] a JarvisResultCache entry (string keys)
  # @param rows [Array<String>] 1 or 2 row-label columns
  # @param across [String] the column whose values become the columns
  # @param value [String] the column shown in the cells
  # @return [Hash] { locals:, subline:, notes: } for the partial, or { refusal: "…" } (X101, X103)
  def build(entry, rows:, across:, value:)
    row_columns = Array(rows).map(&:to_s)
    across = across.to_s
    value = value.to_s
    return { refusal: MALFORMED } unless well_formed?(row_columns, across, value)

    missing = ([*row_columns, across, value] - entry["columns"]).uniq
    return { refusal: "no table shown: #{missing.map { |column| "#{column} not available" }.join('; ')}" } if missing.any?

    grid = Grid.new(entry, row_columns, across, value)
    { locals: grid.locals, subline: grid.subline, notes: grid.notes }
  end

  def well_formed?(row_columns, across, value)
    row_columns.size.between?(1, 2) && across.present? && value.present? && row_columns.exclude?(across) && across != value &&
      row_columns.exclude?(value)
  end

  # One comparison being built: the grouped cells, the caps, the arithmetic
  class Grid
    attr_reader :notes

    def initialize(entry, row_columns, across, value)
      @entry = entry
      @row_columns = row_columns
      @across = across
      @value = value
      @notes = []
      @cells = Hash.new { |hash, key| hash[key] = [] }
      @duplicates = []
      group
      order_across
      order_rows
      @money = money?
      # No Change column beside rows that already are a budget or a gap to it (JarvisKpiLayout)
      @two = @across_shown.size == 2 && !entry["set_against"]
    end

    # What follows the lookup's own header line: "Revenue · by portfolio company × as of" (H101)
    def subline
      what = value_name.presence || @value.humanize
      " · #{what} · by #{@row_columns.map { |c| c.humanize.downcase }.join(' × ')} × #{@across.humanize.downcase}"
    end

    def locals
      {
        row_heading: @row_columns.map(&:humanize).join(LABEL_JOIN),
        across_labels: @across_shown.map { |across| JarvisAnswerTable.cell(across) },
        change: @two,
        # Only a KPI table has notes, and only a table with one gets the column
        notes: @rows_shown.any? { |labels| note_of(labels) },
        body: @rows_shown.map { |labels| body_row(labels) },
        totals: totals_row,
        more: @rows_more,
        built_from: built_from
      }
    end

    private

    # Cached rows land in cells keyed by (labels, across value); the value stays raw until it is formatted
    def group
      skipped = 0
      @entry["rows"].each do |row|
        across = row[@across]
        if across.to_s.strip.empty?
          skipped += 1
          next
        end
        @cells[[@row_columns.map { |column| row[column].to_s }, across.to_s]] << row[@value]
      end
      @notes << "#{skipped} #{skipped == 1 ? 'row' : 'rows'} had no #{@across} and #{skipped == 1 ? 'was' : 'were'} left out" if skipped.positive?
    end

    # E104 — at most 12 across values: the newest when they are dates, the first otherwise
    def order_across
      ordered, kind = JarvisPeriodOrder.sort(@cells.keys.map(&:last))
      @across_shown = ordered
      return if ordered.size <= MAX_ACROSS

      dropped = ordered.size - MAX_ACROSS
      @across_shown = kind == :time ? ordered.last(MAX_ACROSS) : ordered.first(MAX_ACROSS)
      @notes << (kind == :time ? "and #{dropped} earlier periods" : "and #{dropped} more #{@across.humanize.downcase} values")
    end

    # E105 — row labels A to Z, at most 50; a KPI table keeps the lookup's order (the KPIs as asked for, the companies as ranked)
    def order_rows
      labels = @cells.keys.map(&:first).uniq
      labels = labels.sort_by { |parts| parts.map(&:downcase) } unless @entry["keep_order"]
      @rows_shown = labels.first(MAX_ROWS)
      @rows_more = labels.size - @rows_shown.size
      @notes << "and #{@rows_more} more rows" if @rows_more.positive?
    end

    def body_row(labels)
      values = @across_shown.map { |across| @cells[[labels, across]] }
      cells = values.each_with_index.map { |list, index| cell_text(list, labels, @across_shown[index]) }
      row = { label: labels.join(LABEL_JOIN), cells: cells, change: "", percent: "", note: note_of(labels) }
      row.merge!(change_cells(values)) if @two
      row.merge!(exact_cells(labels, values)) if @two && @entry["exact_change"]&.key?(labels)
      # A margin that went from 4.3% to 5.6% rose 1.3 points; "+31.7%" beside it reads as something else
      row[:percent] = "" if [labels.last, value_name].any? { |name| name.to_s.end_with?("(%)") }
      row
    end

    def note_of(labels) = @entry["row_notes"]&.fetch(labels, nil)

    # The change as the lookup worked it out. Nil there means a change would mislead, so none is worked out here from the rounded figures
    # ("turned from a positive to a negative figure" stood beside -118.2%)
    def exact_cells(labels, values)
      percent, amount = @entry["exact_change"].fetch(labels)
      scale = values.flatten.filter_map { |value| JarvisAnswerTable.amount_of(value)&.fetch(:scale) }.max || 2
      { change: amount ? signed(BigDecimal(amount.to_s), [scale, 2].max) : "", percent: percent ? "#{signed(BigDecimal(percent.to_s), 1)}%" : "" }
    end

    def cell_text(list, labels, across)
      case list.size
      when 0 then ""
      when 1 then JarvisAnswerTable.cell(list.first)
      else
        note_duplicate(labels, across)
        "#{list.size} values"
      end
    end

    # E103 — named once per cell, however often the cell is drawn
    def note_duplicate(labels, across)
      @duplicates << [labels, across] unless @duplicates.include?([labels, across])
    end

    # The duplicate note is written after every row has been drawn
    def finish_notes
      return if @duplicates.empty?

      names = @duplicates.first(3).map { |labels, across| "#{labels.join(LABEL_JOIN)} × #{JarvisAnswerTable.cell(across)}" }
      @notes << "#{@duplicates.size} #{@duplicates.size == 1 ? 'cell had' : 'cells had'} more than one value: #{names.join(', ')} — #{DUPLICATE_HINT}"
    end

    # H101 — Change is the second minus the first; blank unless both cells are single numbers
    def change_cells(values)
      first, second = values.map { |list| list.size == 1 ? JarvisAnswerTable.amount_of(list.first) : nil }
      return { change: "", percent: "" } unless first && second

      change_of(first, second)
    end

    def change_of(first, second)
      diff = second[:number] - first[:number]
      percent = first[:number].zero? ? NO_VALUE : "#{signed(diff / first[:number].abs * 100, 1)}%"
      { change: change_text(diff, first, second), percent: percent }
    end

    def change_text(diff, first, second)
      if @money
        amount = JarvisAnswerTable.money(nil, diff.abs, second[:prefix] || first[:prefix])
        return amount if diff.zero?

        "#{diff.negative? ? '-' : '+'}#{amount}"
      else
        signed(diff, [first[:scale], second[:scale]].max)
      end
    end

    # "+5.5", "-1.3", "0.0": rounded half up to the digits asked for
    def signed(number, decimals)
      rounded = number.round(decimals, half: :up)
      text = fixed(rounded.abs, decimals)
      return text if rounded.zero?

      "#{rounded.negative? ? '-' : '+'}#{text}"
    end

    def fixed(number, decimals)
      whole, fraction = number.to_s("F").split(".")
      fraction = fraction.to_s.ljust(decimals, "0")[0, decimals]
      decimals.zero? ? whole : "#{whole}.#{fraction}"
    end

    # H102 — a Total row only when every value in the lookup is money in one currency; KPI values are never totalled
    def money?
      present = @entry["rows"].map { |row| row[@value] }.reject { |v| v.to_s.strip.empty? }
      matches = present.map { |v| JarvisAnswerTable::MONEY.match(v.to_s) }
      present.any? && matches.none?(&:nil?) && matches.pluck(:prefix).uniq.size == 1 && JarvisAnswerTable.currency_for(matches.first[:prefix]).present?
    end

    def totals_row
      finish_notes
      return nil unless @money && @duplicates.empty? && !@entry["cut"] # cut covers truncated and a trim for size

      sums = @across_shown.map do |across|
        singles = @rows_shown.filter_map { |labels| @cells[[labels, across]].first }
        singles.empty? ? nil : singles.sum { |v| JarvisAnswerTable.amount_of(v)[:number] }
      end
      prefix = JarvisAnswerTable.amount_of(@cells.values.flatten.compact.first)[:prefix]
      label = @rows_more.to_i.positive? ? "Total of the #{@rows_shown.size} shown" : "Total (#{@rows_shown.size})"
      row = { label: label, cells: sums.map { |sum| sum ? JarvisAnswerTable.money(nil, sum, prefix) : "" }, change: "", percent: "" }
      # The Change of the totals is only honest when no row is missing a cell
      complete = @rows_shown.all? { |labels| @across_shown.all? { |across| @cells[[labels, across]].size == 1 } }
      row.merge!(change_of({ number: sums[0], prefix:, scale: 2 }, { number: sums[1], prefix:, scale: 2 })) if @two && complete && sums[0] && sums[1]
      row
    end

    # E112 — when the cache kept only some of the lookup's rows the comparison says so
    def built_from
      return nil unless @entry["cut"]

      note = "built from the first #{@entry['rows'].size} of #{@entry['total']} rows"
      @notes << note
      note
    end

    # "Revenue" when the lookup is of one KPI name (a KPI lookup's value column is just "value")
    def value_name
      return nil unless @value == "value" && @entry["columns"].include?("name")

      names = @entry["rows"].filter_map { |row| row["name"].presence }.uniq
      names.one? ? names.first : nil
    end
  end
end
