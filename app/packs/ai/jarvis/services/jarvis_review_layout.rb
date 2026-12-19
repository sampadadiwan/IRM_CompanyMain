# frozen_string_literal: true

# What a review card shows besides the findings (owner, Dec 19, 2026, from the review mocks: "Much better. Build this"): a one-line
# verdict, key-number tiles, tables with a comment column, and trend lines. A pack fills it in Ruby from what it read, so every figure
# here is computed, never written by the model, and the writer never sees it. Stored on the run as review["layout"]; the card, the run
# page and the PDF draw it (jarvis/_review_layout).
#
#   verdict  one sentence: where it stands and what blocks it, with a tone (good, warn, bad)
#   tiles    at most 6: label, value ("₹12.61 cr"), sub ("in 22 days", "+0.10x on Jun 30, 2026"), tone
#   tables   title, columns [{label, num}], rows [{cells: [..], link: "/capital_remittances/1", tone}], total (rows that exist);
#            the card shows CARD_ROWS, the run page and the PDF every stored row (at most ROWS)
#   trends   label, points [[label, value]], suffix ("x", "%"), note; drawn as a small line
#
# Every value is a string already formatted (JarvisReviewFormat); links are app paths only ("/…"), so nothing here can point away.
class JarvisReviewLayout
  TONES = %w[good warn bad neutral].freeze
  MAX_TILES = 6
  MAX_TABLES = 4
  MAX_TRENDS = 3
  ROWS = 50
  CARD_ROWS = 6
  POINTS = 12
  TEXT = 300

  def initialize
    @verdict = nil
    @tiles = []
    @tables = []
    @trends = []
  end

  def verdict(text, tone: "warn")
    @verdict = { "text" => clean(text), "tone" => tone_of(tone) }
  end

  def tile(label, value, sub: nil, tone: "neutral")
    return if @tiles.size >= MAX_TILES

    @tiles << { "label" => clean(label, 40), "value" => clean(value, 30), "sub" => sub && clean(sub, 60), "tone" => tone_of(tone) }.compact
  end

  # @param columns [Array<Hash, String>] {label:, num: true} for a right-aligned figure column, or just the label
  # @param rows [Array<Hash>] {cells: [String…], link: "/path", tone: "bad"}; cells line up with the columns
  # @param total [Integer, nil] how many rows exist when more than were passed (the card says "See all N")
  def table(title, columns, rows, total: nil)
    return if @tables.size >= MAX_TABLES

    cols = columns.map { |column| column_of(column) }
    kept = rows.first(ROWS).map do |row|
      cells = Array(row[:cells] || row["cells"]).first(cols.size).map { |cell| clean(cell, 160) }
      cells += Array.new(cols.size - cells.size, "")
      { "cells" => cells, "link" => path_of(row[:link] || row["link"]), "tone" => (tone = row[:tone] || row["tone"]) && tone_of(tone) }.compact
    end
    @tables << { "title" => clean(title, 80), "columns" => cols, "rows" => kept, "total" => [total.to_i, rows.size].max }
  end

  # @param points [Array<Array(String, Numeric)>] oldest first
  def trend(label, points, suffix: "", note: nil)
    return if @trends.size >= MAX_TRENDS

    kept = points.last(POINTS).filter_map { |name, value| [clean(name, 30), value.to_f.round(2)] if value }
    return if kept.size < 2

    @trends << { "label" => clean(label, 60), "points" => kept, "suffix" => suffix.to_s.first(4), "note" => note && clean(note, 120) }.compact
  end

  def empty? = @verdict.nil? && @tiles.empty? && @tables.empty? && @trends.empty?

  def to_h = empty? ? nil : { "verdict" => @verdict, "tiles" => @tiles, "tables" => @tables, "trends" => @trends }.compact

  # The polyline of a trend for an SVG of width x height (padding 4): "x,y x,y …"
  def self.polyline(points, width, height)
    values = points.map { |point| point.last.to_f }
    low, high = values.minmax
    span = (high - low).zero? ? 1.0 : high - low
    step = values.size > 1 ? (width - 8).to_f / (values.size - 1) : 0
    values.each_with_index.map { |value, index| "#{(4 + (index * step)).round(1)},#{(height - 4 - ((value - low) / span * (height - 8))).round(1)}" }.join(" ")
  end

  private

  def column_of(column)
    return { "label" => clean(column, 40) } unless column.is_a?(Hash)

    { "label" => clean(column[:label] || column["label"], 40), "num" => (true if column[:num] || column["num"]) }.compact
  end

  def clean(text, limit = TEXT) = text.to_s.squish.truncate(limit)

  def tone_of(tone) = TONES.include?(tone.to_s) ? tone.to_s : "neutral"

  # App paths only: "/capital_remittances/1"; anything else (a full URL, "javascript:") is dropped
  def path_of(link)
    text = link.to_s
    text.match?(%r{\A/(?!/)[\w\-./?=&%#]*\z}) ? text : nil
  end
end
