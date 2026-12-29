# frozen_string_literal: true

# Draws a chart from a lookup of the same session (design D13, card ⑥): a Chart.js config built here from the cached rows
# (the same shape as ReportBuilderChartSuggestion#chart), drawn by the existing chart-renderer Stimulus controller. The model
# names the lookup, the x and y columns, an optional series column and a kind; it never writes chart code or figures.
#
#   kinds     line, bar, stacked_bar (a bar chart with stacked scales), scatter (one KPI against another, a point for each company: only from
#             compare_kpi_against_kpi, whose rows hold both figures of one period)
#   x         ordered by JarvisPeriodOrder, the newest 24 kept ("and 6 earlier points")
#   series    A to Z, the first 8 kept ("and 3 more series")
#   y         money in major units on a single currency (named in the axis title), or plain numbers. One column, or an array of up
#             to MAX_Y columns drawn together, each its own dataset named after the column. Several columns cannot be combined with
#             series (one dataset per column OR per series value, never a grid of both), and their money must share one currency
#   duplicate (x, series) points are left empty and named to the model, never summed or picked; but a company held in two funds is not a
#             duplicate: each holding gets its own bar, named with its fund (Dec 21, 2026: Kirana, the largest gain, was left empty)
#   units     KPI values in different units (crores, millions, a store count) are drawn as one chart per unit, up to MAX_UNITS: orders in
#             the millions flattened revenue in crores on one axis (Dec 21, 2026)
#   currency  money in several currencies (Ace's investments in INR and USD) is drawn as one chart per currency in the same card,
#             up to MAX_CURRENCIES; `currency` (an ISO code) draws only that currency's rows. Each row belongs to the currency of its
#             y amounts; a row whose y columns are in two currencies is left out and named. Before Dec 19, 2026 any mix was refused,
#             and a second chart in the same answer replaced the first, so "plot them separately for Rs and dollars" could not work.
#
# Labels go into a canvas, and the spec is a JSON attribute escaped by ERB, so a name with HTML in it is only ever text.
# Column names are matched against the entry's column list with Array#-, never sent to a record (Security item 13).
#
# @see openspec/changes/add-jarvis-console/design.md (D13, card ⑥), lld.md (Method Contracts)
module JarvisAnswerChart
  PARTIAL = "jarvis/answer_chart"
  KINDS = %w[line bar stacked_bar scatter].freeze
  # Past the last colour the shape changes, so that no two companies look the same
  SHAPES = %w[circle triangle rect rectRot].freeze
  SCATTER_KEYS = %w[x_value y_value on_chart].freeze
  MAX_SERIES = 8
  MAX_Y = 4
  MAX_X = 24
  TITLE_MAX = 80
  MAX_CURRENCIES = 3
  MAX_UNITS = 3
  # What tells two rows of one name apart
  QUALIFIERS = %w[fund instrument].freeze
  # What a line of its own is drawn for, when dates run along the chart
  LINES = %w[instrument owner portfolio_company fund name].freeze
  # The Modernize theme's own colours: a canvas cannot read CSS variables, and Chart.js gives every dataset one colour otherwise
  COLORS = %w[#5D87FF #13DEB9 #FFAE1F #FA896B #539BFF #8763DA #49BEFF #7C8FAC].freeze

  module_function

  # @param session [JarvisSession]
  # @param turn_seq [Integer]
  # @return [Hash, nil] { html:, notes:, replace: } for a chart, { refusal: } in words for the model, nil when the lookup is unknown (X107)
  def render(session:, call_ref:, x:, y:, kind:, turn_seq:, series: nil, title: nil, currency: nil, only: nil)
    entry = JarvisResultCache.read(session, call_ref)
    return nil unless entry

    picked = JarvisRowPick.call(entry, only)
    return { refusal: picked.refusal } if picked.refusal

    # The total row is for the table: as a bar beside the companies it would dwarf them. A KPI total over several dates is a line worth drawing
    entry = picked.entry.merge("rows" => picked.entry["rows"].reject { |row| row["row_type"] == PortfolioHoldingComparison::TOTAL || (x.to_s == "portfolio_company" && JarvisKpiRows.combined?(picked.entry, row)) })

    kind = kind.to_s
    return { refusal: "chart kind must be line, bar, stacked_bar or scatter" } unless KINDS.include?(kind)

    x = x.to_s
    # A `_spoken` column is the words for an amount; the chart plots the amount itself (same rule as show_table)
    ys = Array(y).map { |column| column.to_s.delete_suffix("_spoken") }.compact_blank.uniq
    series = series.to_s.presence
    return { refusal: "no chart shown: pass at least one y column" } if ys.empty?

    # Two KPIs against each other are a scatter chart, even when a line was asked for: a line would join one company to the next
    paired = SCATTER_KEYS.all? { |column| entry["columns"].include?(column) }
    return { refusal: "a scatter chart is drawn from compare_kpi_against_kpi: look the two KPIs up with it first" } if kind == "scatter" && !paired
    return draw_scatter(session, entry, title, turn_seq, picked.notes) if paired && (kind == "scatter" || x == "x_value")

    entry, ys, series, named = kpi_names_as_series(entry, ys, series)
    return { refusal: named } if named
    return { refusal: "Chart at most #{MAX_Y} columns at once" } if ys.size > MAX_Y
    return { refusal: "Chart several columns, or one column split by series, not both" } if ys.size > 1 && series

    missing = ([x, *ys, series].compact - entry["columns"]).uniq
    return { refusal: "no chart shown: #{missing.map { |column| "#{column} not available" }.join('; ')}" } if missing.any?

    # One colour per bar of the same column says nothing, and it hid which rows were repeated
    series = nil if series == x
    # A line over time is one thing's history: CareFirst's shares and its bridge note were one line, and the note read as a crash
    series ||= line_for_each(entry, x) if ys.size == 1
    entry = name_repeats(entry, x) unless series || dates?(entry, x)
    built = units_mixed?(entry, ys) ? build_by_unit(entry, x:, ys:, series:, kind:) : build_by_currency(entry, x:, ys:, series:, kind:, currency:)
    return { refusal: built[:refusal] } if built[:refusal]

    heading = chart_heading(ys, x, series)
    charts = built[:charts] || [[nil, built[:spec]]]
    first_code, first_spec = charts.first
    locals = {
      header: JarvisAnswerTable.header(session, entry), title: title.to_s.squish.truncate(TITLE_MAX).presence,
      heading: [heading, first_code].compact.join(" · "), spec: first_spec, turn_seq: turn_seq.to_i,
      extra_charts: charts.drop(1).map { |code, spec| { "heading" => "#{heading} · #{code}", "spec" => spec } }
    }
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: locals)
    { html: html, notes: picked.notes + built[:notes], drawn: drawn_words(charts), replace: replace?(session, turn_seq), snapshot: { kind: "chart", locals: locals } }
  end

  def draw_scatter(session, entry, title, turn_seq, notes)
    built = scatter(entry["rows"])
    return built if built[:refusal]

    locals = { header: JarvisAnswerTable.header(session, entry), title: title.to_s.squish.truncate(TITLE_MAX).presence, heading: built[:heading], spec: built[:spec],
               turn_seq: turn_seq.to_i, extra_charts: [] }
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: locals)
    { html:, notes: notes + built[:notes], drawn: drawn_words([[nil, built[:spec]]]), replace: replace?(session, turn_seq), snapshot: { kind: "chart", locals: } }
  end

  # One KPI against another, each company a point with its own colour, so that the legend and the tooltip name it. Shared with the Support Assistant
  # @param rows [Array<Hash>] PortfolioKpiPairs' rows, string keys
  # @return [Hash] { spec:, heading:, notes: } or { refusal: }
  def scatter(rows)
    drawn, left_out = rows.partition { |row| row["on_chart"] }
    return { refusal: "no chart shown: only #{drawn.size} of these companies has both figures, and a scatter needs two or more" } if drawn.size < 2

    notes = []
    notes << "the #{MAX_X} with the highest #{drawn.first['x_kpi']} are drawn, #{drawn.size - MAX_X} more are not" if drawn.size > MAX_X
    drawn = drawn.first(MAX_X)
    notes << "not on the chart, say so: #{left_out.pluck('portfolio_company').to_sentence}" if left_out.any?
    dates = drawn.pluck("as_of").uniq
    notes << "the points are of different dates: say so" if dates.many?
    datasets = drawn.each_with_index.map do |row, at|
      color = COLORS[at % COLORS.size]
      { "label" => row["portfolio_company"], "data" => [{ "x" => row["x_value"].to_f, "y" => row["y_value"].to_f }], "borderColor" => color, "backgroundColor" => color,
        "pointStyle" => SHAPES[(at / COLORS.size) % SHAPES.size], "pointRadius" => 7, "pointHoverRadius" => 9 }
    end
    first = drawn.first
    { spec: scatter_spec(datasets, axis_name(first, "x"), axis_name(first, "y")), notes:,
      heading: ["#{first['y_kpi']} against #{first['x_kpi']}", (dates.first if dates.one?)].compact.join(" · ") }
  end

  # "Revenue (crores)"
  def axis_name(row, side)
    unit = row["#{side}_unit"].presence
    [row["#{side}_kpi"], ("(#{unit})" if unit)].compact.join(" ")
  end

  def scatter_spec(datasets, across, up)
    scales = { "x" => across, "y" => up }.transform_values { |text| { "title" => { "display" => true, "text" => text } } }
    { "type" => "scatter", "data" => { "datasets" => datasets },
      "options" => { "responsive" => true, "maintainAspectRatio" => false, "scales" => scales, "plugins" => { "legend" => { "labels" => { "usePointStyle" => true } } } } }
  end

  # "Plot the revenue, the EBITDA and the PAT" is asked for as y: [Revenue, EBITDA, PAT], but a KPI lookup has one `value` column and the KPI
  # in `name`. Refusing it made the model draw every KPI instead, so the names are read as what they are: the lines to draw.
  # @return [Array(Hash, Array, String, String)] entry, y columns, series, and a refusal (nil when there is none)
  def kpi_names_as_series(entry, ys, series)
    return [entry, ys, series, nil] unless %w[name value].all? { |column| entry["columns"].include?(column) } && !ys.intersect?(entry["columns"])

    picked = JarvisRowPick.call(entry, { "column" => "name", "values" => ys })
    # "irr" is neither a column nor a KPI of this lookup: say so first, then what there is
    return [entry, ys, series, "no chart shown: #{ys.to_sentence} not available. #{picked.refusal}"] if picked.refusal

    # Several KPIs of several companies would need a grid of lines nobody can read
    companies = picked.entry["rows"].pluck("portfolio_company").uniq.size
    return [entry, ys, series, "Chart several KPIs of one company, or one KPI of several companies (use only to pick)"] if companies > 1 && picked.entry["rows"].pluck("name").uniq.size > 1

    [picked.entry, ["value"], companies > 1 ? "portfolio_company" : "name", nil]
  end

  def dates?(entry, x) = JarvisPeriodOrder.sort(entry["rows"].filter_map { |row| row[x].presence&.to_s }).last == :time

  # @return [String, nil] the column whose values each need a line of their own when x is a date: the one that leaves one value per date, or
  #   the first that differs at all
  def line_for_each(entry, x)
    return unless dates?(entry, x)

    # A column that is different on every row names the points, not the lines: fourteen capital calls became fourteen lines of one point each
    counts = (LINES & entry["columns"]).index_with { |column| entry["rows"].filter_map { |row| row[column].presence }.uniq.size }
    several = counts.select { |_column, n| n > 1 && n < entry["rows"].size }.keys
    several.find { |column| entry["rows"].map { |row| row.values_at(x, column) }.uniq.size == entry["rows"].size } || several.find { |column| counts[column] <= MAX_SERIES }
  end

  # "Kirana" twice becomes "Kirana (Fund I)" and "Kirana (Fund II)" when that tells every row apart; otherwise the entry is left as it is
  def name_repeats(entry, x)
    rows = entry["rows"]
    repeated = rows.pluck(x).tally.select { |name, n| name.present? && n > 1 }.keys
    return entry if repeated.empty?

    able = (QUALIFIERS & entry["columns"]) - [x]
    # One column when that is enough, else both: Kirana by fund, CareFirst by instrument. Without it the two largest gains had no bar
    columns = [*able.zip, able].find { |list| list.any? && rows.map { |row| row.values_at(x, *list) }.uniq.size == rows.size }
    return entry unless columns

    entry.merge("rows" => rows.map do |row|
      apart = columns.filter_map { |column| row[column].presence }
      repeated.include?(row[x]) && apart.any? ? row.merge(x => "#{row[x]} (#{apart.join(', ')})") : row
    end)
  end

  # A price given as a plain number beside its currency: "Per share value (INR)", when all of them are in one
  def plain_currency(entry, ys)
    return unless ys.one? && entry["columns"].include?("currency") && ys.first.match?(/value|price|amount|cost|nav|gain/)

    codes = entry["rows"].filter_map { |row| row["currency"].presence }.uniq
    "#{ys.first.humanize} (#{codes.first})" if codes.one?
  end

  # A KPI's unit and currency, as one word pair; blank for a lookup that is not of KPIs
  def unit_of(row) = [row["currency"], row["unit"]].compact_blank.join(" ")

  def units_mixed?(entry, ys) = ys == ["value"] && entry["columns"].include?("unit") && plotted(entry).map { |row| unit_of(row) }.uniq.size > 1

  def plotted(entry) = entry["rows"].reject { |row| row["value"].to_s.strip.empty? }

  # One chart per unit in the same card, the unit most rows are in first
  def build_by_unit(entry, x:, ys:, series:, kind:)
    groups = plotted(entry).group_by { |row| unit_of(row) }.sort_by { |_unit, rows| -rows.size }
    return { refusal: "the values are in #{groups.size} different units (#{groups.map { |unit, _| unit.presence || 'no unit' }.join(', ')}); use only to pick what to chart" } if groups.size > MAX_UNITS

    notes = ["drawn as #{groups.size} charts, one per unit (#{groups.map { |unit, _| unit.presence || 'no unit' }.join(', ')}), because different units cannot share a scale"]
    # A skipped period has a unit and no value: it goes on its unit's chart, where the line breaks
    gaps = (entry["rows"] - plotted(entry)).group_by { |row| unit_of(row) }
    charts = groups.map do |unit, rows|
      built = build(entry.merge("rows" => unit.present? ? rows + gaps.fetch(unit, []) : rows), x:, ys:, series:, kind:)
      return built if built[:refusal]

      notes.concat(built[:notes])
      [unit.presence || "no unit recorded", built[:spec]]
    end
    { charts:, notes: }
  end

  # Two values for every point: what would tell them apart, when the lookup has it
  def nothing_single(entry, x)
    series = (LINES & entry["columns"]) - [x]
    "every #{x.humanize.downcase} has more than one value, so nothing can be drawn: #{"pass series (one of #{series.join(', ')}), or " if series.any?}pass only to pick one value for each"
  end

  # What is on the chart, for the model: "Revenue, EBITDA and PAT, 4 points each". It can then only claim what is there
  def drawn_words(charts)
    charts.flat_map do |_code, spec|
      sets = spec.dig("data", "datasets")
      points = sets.map { |set| set["data"].compact.size }
      "#{sets.pluck('label').to_sentence} (#{points.minmax.uniq.join(' to ')} #{'point'.pluralize(points.max.to_i)}#{' each' if sets.size > 1})"
    end.join("; ")
  end

  # E118 — the first chart of a turn is drawn; a second one in the same turn replaces it. SET NX says whether one existed.
  def replace?(session, turn_seq)
    ttl = [(session.expires_at - Time.current).ceil, 1].max
    !JarvisLimits.redis.set("jarvis:chart:#{session.id}:#{turn_seq.to_i}", "1", nx: true, ex: ttl)
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisAnswerChart] chart key skipped session=#{session.id}: #{e.class} #{e.message}")
    false
  end

  def chart_heading(ys, x, series)
    ["#{ys.map(&:humanize).to_sentence} by #{x.humanize.downcase}", (series ? "per #{series.humanize.downcase}" : nil)].compact.join(" ")
  end

  # @return [Hash] { spec:, notes: }, { charts: [[ISO code, spec], ...], notes: } or { refusal: }
  def build_by_currency(entry, x:, ys:, series:, kind:, currency:)
    groups = entry["rows"].group_by { |row| row_currency(row, ys) }
    notes = []
    notes << "#{groups[:mixed].size} rows with amounts in two currencies left out" if groups.key?(:mixed)
    codes = groups.keys.grep(String).index_with { |prefix| JarvisAnswerTable.currency_for(prefix) || prefix }

    if currency.present?
      wanted = currency.to_s.strip.upcase
      prefix = codes.key(wanted)
      return { refusal: "no #{wanted} amounts to chart#{"; the lookup has #{codes.values.sort.to_sentence}" if codes.any?}" } unless prefix

      built = build(entry.merge("rows" => groups[prefix] + groups.fetch(nil, [])), x:, ys:, series:, kind:)
      return built if built[:refusal]

      return built.merge(charts: [[wanted, built[:spec]]], notes: notes + built[:notes])
    end
    # Every row mixes currencies across the y columns: nothing can be split out
    return { refusal: "#{ys.map(&:humanize).to_sentence} are in different currencies; chart them separately" } if codes.empty? && groups.key?(:mixed)

    if codes.size <= 1
      built = build(entry.merge("rows" => entry["rows"] - groups.fetch(:mixed, [])), x:, ys:, series:, kind:)
      return built[:refusal] ? built : built.merge(notes: notes + built[:notes])
    end
    return { refusal: "the amounts are in #{codes.size} currencies (#{codes.values.sort.to_sentence}); pass currency to chart one" } if codes.size > MAX_CURRENCIES

    charts = codes.sort_by { |_prefix, code| code }.map do |prefix, code|
      built = build(entry.merge("rows" => groups[prefix]), x:, ys:, series:, kind:)
      return { refusal: "#{code}: #{built[:refusal]}" } if built[:refusal]

      notes.concat(built[:notes].map { |note| "#{code}: #{note}" })
      [code, built[:spec]]
    end
    { charts: charts, notes: ["drawn as #{charts.size} charts, one per currency (#{charts.map(&:first).to_sentence})", *notes] }
  end

  # The currency prefix of the row's y amounts; nil when none is money, :mixed when they are in two currencies
  def row_currency(row, ys)
    prefixes = ys.filter_map { |y| JarvisAnswerTable.amount_of(row[y])&.fetch(:prefix) }.uniq
    return nil if prefixes.empty?

    prefixes.one? ? prefixes.first : :mixed
  end

  # @return [Hash] { spec:, notes: } or { refusal: }
  def build(entry, x:, ys:, series:, kind:)
    amounts = ys.index_with { |y| entry["rows"].map { |row| JarvisAnswerTable.amount_of(row[y]) } }
    empty = ys.find { |y| amounts[y].none? }
    return { refusal: "#{empty} has no numbers to plot" } if empty

    # Prefix per column: one column mixing currencies, or several columns in unlike currencies (or money beside plain numbers)
    per_column = amounts.transform_values { |list| list.compact.pluck(:prefix).uniq }
    return { refusal: "the amounts are in different currencies" } if per_column.values.any? { |list| list.size > 1 }

    prefixes = per_column.values.flatten.uniq
    # A plain number column has no prefix: compare as a distinct "currency" so money is never drawn on a plain-number axis
    kinds = per_column.values.map(&:first).uniq
    return { refusal: "#{ys.map(&:humanize).to_sentence} are in different currencies; chart them separately" } if ys.size > 1 && kinds.size > 1

    notes = []
    labels = x_labels(entry, x, notes)
    names = series_names(entry, series, ys, notes)
    datasets = []
    ys.each do |y|
      points = points(entry, x, y, series, notes, tag: ys.size > 1 ? y.humanize : nil)
      names.each { |name| datasets << dataset(name, datasets.size, labels, points, kind, series ? name : nil, y) }
    end
    # An empty frame was drawn, and called a chart
    return { refusal: nothing_single(entry, x) } if datasets.all? { |set| set["data"].none? }

    # A company with no figure is in the legend and nowhere on the chart: the model must not say it is shown
    blank = series ? datasets.select { |set| set["data"].none? }.pluck("label") : []
    notes << "#{blank.to_sentence} #{blank.one? ? 'has' : 'have'} no figure in this lookup and nothing is drawn for #{blank.one? ? 'it' : 'them'}: say so" if blank.any?
    notes.concat(gap_notes(labels, datasets)) if kind == "line"
    currency = prefixes.first && JarvisAnswerTable.currency_for(prefixes.first)
    # "Crores", not "Value", when the rows say their unit
    unit = ys == ["value"] ? entry["rows"].filter_map { |row| unit_of(row).presence }.first : plain_currency(entry, ys)
    axis = currency || unit&.upcase_first || (ys.size > 1 ? ys.map(&:humanize).join(" / ") : ys.first.humanize)
    { spec: spec(kind, labels.map { |value| JarvisAnswerTable.cell(value) }, datasets, axis), notes: notes }
  end

  # Dates at which no line has a point: the picture shows a break and the voice has to say why
  def gap_notes(labels, datasets)
    empty = labels.each_index.select { |at| datasets.all? { |set| set["data"][at].nil? } }.map { |at| JarvisAnswerTable.cell(labels[at]) }
    empty.any? ? ["no figure for #{empty.to_sentence}, so the line breaks there: say so"] : []
  end

  def x_labels(entry, x, notes)
    ordered, order = JarvisPeriodOrder.sort(entry["rows"].filter_map { |row| row[x].presence&.to_s })
    return ordered if ordered.size <= MAX_X

    dropped = ordered.size - MAX_X
    notes << (order == :time ? "and #{dropped} earlier points" : "and #{dropped} more points")
    order == :time ? ordered.last(MAX_X) : ordered.first(MAX_X)
  end

  def series_names(entry, series, ys, notes)
    return [nil] unless series

    # Those with a figure first: thirteen companies in alphabetical order drew four that had none and left out four that had
    drawn = entry["rows"].select { |row| ys.any? { |y| JarvisAnswerTable.amount_of(row[y]) } }.to_set { |row| row[series].to_s }
    names = entry["rows"].filter_map { |row| row[series].presence&.to_s }.uniq.sort_by { |name| [drawn.include?(name) ? 0 : 1, name.downcase] }
    notes << "and #{names.size - MAX_SERIES} more series" if names.size > MAX_SERIES
    names.first(MAX_SERIES)
  end

  # { [series name, x value] => amount or :duplicate }; a duplicate point is named once
  def points(entry, x, y, series, notes, tag: nil)
    grouped = Hash.new { |hash, key| hash[key] = [] }
    entry["rows"].each do |row|
      amount = JarvisAnswerTable.amount_of(row[y])
      grouped[[series ? row[series].to_s : nil, row[x].to_s]] << amount&.fetch(:number) if amount
    end
    duplicates = grouped.select { |_key, list| list.size > 1 }.keys
    notes << "#{duplicates.map { |name, at| [tag, name, JarvisAnswerTable.cell(at)].compact.join(' × ') }.first(3).join(', ')} had more than one value and is left empty" if duplicates.any?
    grouped.transform_values { |list| list.one? ? list.first : nil }
  end

  def dataset(name, index, labels, points, kind, series_key, y)
    color = COLORS[index % COLORS.size]
    base = { "label" => name || y.humanize, "data" => labels.map { |at| points[[series_key, at]]&.to_f }, "borderWidth" => kind == "line" ? 2 : 1,
             "borderColor" => color, "backgroundColor" => color }
    kind == "line" ? base.merge("tension" => 0.2, "fill" => false) : base
  end

  def spec(kind, labels, datasets, axis_title)
    scales = { "y" => { "title" => { "display" => true, "text" => axis_title } } }
    scales = { "x" => { "stacked" => true }, "y" => scales["y"].merge("stacked" => true) } if kind == "stacked_bar"
    { "type" => kind == "line" ? "line" : "bar", "data" => { "labels" => labels, "datasets" => datasets },
      "options" => { "responsive" => true, "maintainAspectRatio" => false, "scales" => scales } }
  end
end
