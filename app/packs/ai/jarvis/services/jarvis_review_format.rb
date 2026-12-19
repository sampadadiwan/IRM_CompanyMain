# frozen_string_literal: true

# How a review's layout writes figures (owner, Dec 19, 2026, the review mocks: "INR 126,141,200.00" is unreadable; key numbers in tiles,
# data in tables). One place, so the card, the run page and the PDF read the same:
#
#   money(126_141_200, "INR")   "₹12.61 cr"      a crore and above in crore, a lakh and above in lakh, smaller amounts whole rupees
#   money(4_200_000, "USD")     "$4.20 M"        other currencies in millions / thousands
#   count(5_550_000, "INR")     "55,50,000"      Indian digit groups for a rupee fund, thousands groups otherwise
#   percent(13.04)              "13.0%"          signed: "+13.0%"; points(2.14) "+2.1 pts"; multiple(1.4) "1.40x"
#   date(Date)                  "Jan 10, 2027"   the locale's abbr_month_day_year (config/locales), never a hard-coded strftime
#
# Every value is worked out in Ruby from what the pack read; the writer model never sees or writes these strings.
module JarvisReviewFormat
  SYMBOLS = { "INR" => "₹", "USD" => "$", "EUR" => "€", "GBP" => "£", "SGD" => "S$", "AED" => "AED " }.freeze

  module_function

  def money(amount, currency)
    return "–" if amount.nil?

    value = amount.to_d
    sign = value.negative? ? "-" : ""
    value = value.abs
    code = currency.to_s.upcase
    symbol = SYMBOLS.fetch(code) { code.present? ? "#{code} " : "" }
    "#{sign}#{symbol}#{code == 'INR' || code.blank? ? indian_scale(value) : international_scale(value)}"
  end

  def indian_scale(value)
    return "#{decimals(value / (10**7))} cr" if value >= 10**7
    return "#{decimals(value / (10**5))} L" if value >= 10**5

    count(value.round, "INR")
  end

  def international_scale(value)
    return "#{decimals(value / (10**9))} B" if value >= 10**9
    return "#{decimals(value / (10**6))} M" if value >= 10**6
    return "#{decimals(value / (10**3))} K" if value >= 10**4

    count(value.round, nil)
  end

  def decimals(value) = format("%.2f", value)

  # Whole number with digit groups: Indian (12,34,567) for a rupee fund, else thousands (1,234,567)
  def count(number, currency = nil)
    return "–" if number.nil?

    whole = number.to_d.round.to_i
    digits = whole.abs.to_s
    grouped = if currency.to_s.upcase == "INR" && digits.size > 3
                "#{digits[0..-4].reverse.scan(/\d{1,2}/).join(',').reverse},#{digits[-3..]}"
              else
                digits.reverse.scan(/\d{1,3}/).join(",").reverse
              end
    "#{'-' if whole.negative?}#{grouped}"
  end

  def percent(value, signed: false)
    return "–" if value.nil?

    rounded = value.to_d.round(1)
    "#{'+' if signed && rounded.positive?}#{format('%.1f', rounded)}%"
  end

  def points(value)
    return "–" if value.nil?

    rounded = value.to_d.round(1)
    "#{'+' if rounded.positive?}#{format('%.1f', rounded)} pts"
  end

  def multiple(value) = value.nil? ? "–" : "#{format('%.2f', value.to_d)}x"

  def date(value)
    return "–" if value.blank?

    day = value.is_a?(String) ? Date.iso8601(value) : value.to_date
    I18n.l(day, format: :abbr_month_day_year)
  rescue ArgumentError
    value.to_s
  end
end
