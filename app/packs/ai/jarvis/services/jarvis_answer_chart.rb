# frozen_string_literal: true

# Draws a chart from a lookup of the same session (design D13, card ⑥): a Chart.js config built here from the cached rows
# (the same shape as ReportBuilderChartSuggestion#chart), drawn by the existing chart-renderer Stimulus controller. The model
# names the lookup, the x and y columns, an optional series column and a kind; it never writes chart code or figures.
#
#   kinds     line, bar, stacked_bar (a bar chart with stacked scales)
#   x         ordered by JarvisPeriodOrder, the newest 24 kept ("and 6 earlier points")
#   series    A to Z, the first 8 kept ("and 3 more series")
#   y         money in major units on a single currency (named in the axis title), or plain numbers. One column, or an array of up
#             to MAX_Y columns drawn together, each its own dataset named after the column. Several columns cannot be combined with
#             series (one dataset per column OR per series value, never a grid of both), and their money must share one currency
#   duplicate (x, series) points are left empty and named to the model, never summed or picked
#
# Labels go into a canvas, and the spec is a JSON attribute escaped by ERB, so a name with HTML in it is only ever text.
# Column names are matched against the entry's column list with Array#-, never sent to a record (Security item 13).
#
# @see openspec/changes/add-jarvis-console/design.md (D13, card ⑥), lld.md (Method Contracts)
module JarvisAnswerChart
  PARTIAL = "jarvis/answer_chart"
  KINDS = %w[line bar stacked_bar].freeze
  MAX_SERIES = 8
  MAX_Y = 4
  MAX_X = 24
  TITLE_MAX = 80
  # The Modernize theme's own colours: a canvas cannot read CSS variables, and Chart.js gives every dataset one colour otherwise
  COLORS = %w[#5D87FF #13DEB9 #FFAE1F #FA896B #539BFF #8763DA #49BEFF #7C8FAC].freeze

  module_function

  # @param session [JarvisSession]
  # @param turn_seq [Integer]
  # @return [Hash, nil] { html:, notes:, replace: } for a chart, { refusal: } in words for the model, nil when the lookup is unknown (X107)
  def render(session:, call_ref:, x:, y:, kind:, turn_seq:, series: nil, title: nil)
    entry = JarvisResultCache.read(session, call_ref)
    return nil unless entry

    kind = kind.to_s
    return { refusal: "chart kind must be line, bar or stacked_bar" } unless KINDS.include?(kind)

    x = x.to_s
    ys = Array(y).map(&:to_s).compact_blank.uniq
    series = series.to_s.presence
    return { refusal: "no chart shown: pass at least one y column" } if ys.empty?
    return { refusal: "Chart at most #{MAX_Y} columns at once" } if ys.size > MAX_Y
    return { refusal: "Chart several columns, or one column split by series, not both" } if ys.size > 1 && series

    missing = ([x, *ys, series].compact - entry["columns"]).uniq
    return { refusal: "no chart shown: #{missing.map { |column| "#{column} not available" }.join('; ')}" } if missing.any?

    built = build(entry, x:, ys:, series:, kind:)
    return { refusal: built[:refusal] } if built[:refusal]

    locals = {
      header: JarvisAnswerTable.header(session, entry), title: title.to_s.squish.truncate(TITLE_MAX).presence,
      heading: chart_heading(ys, x, series), spec: built[:spec], turn_seq: turn_seq.to_i
    }
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: locals)
    { html: html, notes: built[:notes], replace: replace?(session, turn_seq), snapshot: { kind: "chart", locals: locals } }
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
    names = series_names(entry, series, notes)
    datasets = []
    ys.each do |y|
      points = points(entry, x, y, series, notes, tag: ys.size > 1 ? y.humanize : nil)
      names.each { |name| datasets << dataset(name, datasets.size, labels, points, kind, series ? name : nil, y) }
    end
    currency = prefixes.first && JarvisAnswerTable.currency_for(prefixes.first)
    axis = currency || (ys.size > 1 ? ys.map(&:humanize).join(" / ") : ys.first.humanize)
    { spec: spec(kind, labels.map { |value| JarvisAnswerTable.cell(value) }, datasets, axis), notes: notes }
  end

  def x_labels(entry, x, notes)
    ordered, order = JarvisPeriodOrder.sort(entry["rows"].filter_map { |row| row[x].presence&.to_s })
    return ordered if ordered.size <= MAX_X

    dropped = ordered.size - MAX_X
    notes << (order == :time ? "and #{dropped} earlier points" : "and #{dropped} more points")
    order == :time ? ordered.last(MAX_X) : ordered.first(MAX_X)
  end

  def series_names(entry, series, notes)
    return [nil] unless series

    names = entry["rows"].filter_map { |row| row[series].presence&.to_s }.uniq.sort_by(&:downcase)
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
