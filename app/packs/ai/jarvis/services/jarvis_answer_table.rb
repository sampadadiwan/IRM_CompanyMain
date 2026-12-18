# frozen_string_literal: true

# Draws an answer table from a lookup of the same session (design D5, card ⑥). The rows come only from the result cache,
# never from what the model says; the header line is written by CapHive from the lookup actually made; a column the lookup
# did not return is left out; at most 50 rows are shown ("and N more"); a money column gets a Total row computed here from
# the rows shown. The model's title is shown small and escaped by the partial.
#
# Cells are plain strings built here (dates through l(...)) so the partial only prints them. Column names are matched
# against the cached column list with Array#&, never sent to a record (Security item 13).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑥)
module JarvisAnswerTable
  PARTIAL = "jarvis/answer_table"
  # A money string as Money#format writes it: a currency prefix, then digits with a delimiter
  MONEY = /\A(?<prefix>[^\d\s-]+)\s?(?<number>-?[\d,]+(?:\.\d+)?)\z/
  ISO_DATE = /\A\d{4}-\d{2}-\d{2}\z/
  ISO_TIME = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/
  TITLE_MAX = 80

  module_function

  # @param session [JarvisSession]
  # @param call_ref [String] the lookup to draw
  # @param columns [Array<String>] the columns the model asked for
  # @param title [String, nil]
  # @return [Hash, nil] { html:, dropped_columns:, empty_columns:, shown_columns: } or nil when the reference is unknown or expired (X14)
  def render(session:, call_ref:, columns:, title: nil)
    entry = JarvisResultCache.read(session, call_ref)
    return nil unless entry

    wanted = Array(columns).map(&:to_s)
    shown = wanted & entry["columns"]
    dropped = wanted - entry["columns"]
    rows = entry["rows"].first(JarvisResultCache::MAX_ROWS)
    # A column with no value in any row shown (e.g. a date nobody has set yet) is not drawn; the model is told (E7 style)
    empty = shown.select { |column| rows.all? { |row| row[column].to_s.strip.empty? } }
    shown -= empty
    return { html: nil, dropped_columns: dropped, empty_columns: empty, shown_columns: [] } if shown.empty?

    totals = shown.index_with { |column| money_total(rows.pluck(column)) }.compact
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: {
                                          header: header(session, entry), title: title.to_s.squish.truncate(TITLE_MAX).presence, columns: shown,
                                          labels: shown.index_with(&:humanize), rows: rows.map { |row| shown.map { |column| cell(row[column]) } },
                                          more: [entry["total"].to_i - rows.size, 0].max, totals: shown.map { |column| totals[column] }, total_count: rows.size,
                                          show_totals: totals.any?
                                        })
    { html: html, dropped_columns: dropped, empty_columns: empty, shown_columns: shown }
  end

  # "Capital remittances · Fund II · Call 4 · status = Pending · 17 Dec 2026 09:11" — the lookup's own words and time
  def header(session, entry)
    label = JarvisFilterLabel.call(user: session.user, tool_name: entry["tool"], args: entry["args"])
    time = I18n.l(Time.zone.parse(entry["fetched_at"]), format: :abbr_date_time)
    [label, time].compact_blank.join(" · ")
  end

  def cell(value)
    case value
    when nil then ""
    when ISO_DATE then I18n.l(Date.iso8601(value))
    when ISO_TIME then I18n.l(Time.zone.parse(value), format: :abbr_date_time)
    when true then "Yes"
    when false then "No"
    else money(value) || value.to_s
    end
  end

  # Currency symbols the tools write, to the currency they stand for ("$" is read as USD)
  def currency_for(symbol)
    @currency_for ||= {}
    @currency_for[symbol] ||= if symbol == "$" then "USD"
                              else Money::Currency.table.values.find { |c| c[:symbol] == symbol }&.fetch(:iso_code)
                              end
  end

  # The app's own money format for the currency (CurrencyHelper#money_to_currency: Indian 1,10,00,000.00 for INR, 1,100,000.00
  # elsewhere), so the table reads like every other screen. Text that is not money, or in a currency we do not know, is left as it is.
  def money(value, number = nil, prefix = nil)
    unless number
      match = MONEY.match(value.to_s)
      return nil unless match

      number = BigDecimal(match[:number].delete(","))
      prefix = match[:prefix]
    end
    currency = currency_for(prefix)
    return nil unless currency

    ApplicationController.helpers.money_to_currency(Money.from_amount(number, currency), {})
  end

  # @return [String, nil] the column's total in the app's money format, nil when it is not a column of money
  def money_total(values)
    present = values.compact.reject { |value| value.to_s.strip.empty? }
    matches = present.map { |value| MONEY.match(value.to_s) }
    return nil if present.empty? || matches.any?(&:nil?)

    sum = matches.sum { |match| BigDecimal(match[:number].delete(",")) }
    money(nil, sum, matches.first[:prefix])
  end
end
