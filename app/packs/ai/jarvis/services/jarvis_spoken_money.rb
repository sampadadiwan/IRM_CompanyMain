# frozen_string_literal: true

# A money value written for SPEAKING in the firm's style (design D18): "4.2 crore rupees", "1.1 million dollars". Models misread
# "₹1,10,00,000.00" and "4.20 Cr"; Rails writes the words once, the way the firm asked (JarvisHouseRule), and the lookup answer
# carries them next to the exact figure so the model reads them instead of converting.
#
#   style by_currency     rupees in crore and lakh, every other currency in million and billion
#         indian          crore and lakh whatever the currency
#         international   million and billion whatever the currency
#   decimals              digits after the point, 0 to 2; fixed ("42.0 million", "4.20 crore"); thousands and plain amounts are whole.
#                         At 1, an amount that is exact at two decimals keeps both ("1.25 crore"): a sum may follow. A write-off of 1.25 crore
#                         was handed over as 1.3, and 5.00 crore less it was said as 3.7 (Dec 28, 2026)
#
# @see openspec/changes/add-jarvis-console/design.md (D18), lld.md (Algorithms "Spoken money")
module JarvisSpokenMoney
  INDIAN = [[10_000_000, "crore"], [100_000, "lakh"], [1_000, "thousand"]].freeze
  INTERNATIONAL = [[1_000_000_000, "billion"], [1_000_000, "million"], [1_000, "thousand"]].freeze
  CURRENCY_WORDS = { "INR" => "rupees", "USD" => "dollars", "EUR" => "euros", "GBP" => "pounds" }.freeze

  module_function

  # @param amount [BigDecimal, Numeric] in major units (rupees, dollars)
  # @param currency [String] ISO code ("INR")
  # @param style [String] by_currency, indian or international
  # @param decimals [Integer] 0..2
  # @return [String] e.g. "4.2 crore rupees"
  def say(amount, currency, style: "by_currency", decimals: 1)
    number = BigDecimal(amount.to_s)
    word = CURRENCY_WORDS.fetch(currency.to_s.upcase, currency.to_s.upcase)
    sign = number.negative? ? "minus " : ""
    "#{sign}#{words(number.abs, scale_for(style, currency), decimals.to_i.clamp(0, 2))} #{word}".squish
  end

  # The scales the firm's style uses for this currency
  def scale_for(style, currency)
    case style.to_s
    when "indian" then INDIAN
    when "international" then INTERNATIONAL
    else currency.to_s.upcase == "INR" ? INDIAN : INTERNATIONAL
    end
  end

  def words(number, scales, decimals)
    unit, name = scales.detect { |size, _name| number >= size }
    return plain(number) unless unit
    return "#{(number / unit).to_i} #{name}" if unit == 1_000 && (number % unit).zero?
    # A thousand that is not a whole number of thousands is said in full, never rounded ("75,250", not "75 thousand")
    return plain(number) if unit == 1_000

    scaled = number / unit
    # A thousand crore (or million...) and above is said whole and grouped: "2,160 crore", never "2160.0 crore" (a CFO reads the decimal of a
    # four-digit crore figure as noise, and an ungrouped "2160" as a typo). Dec 19, 2026, jarvis_cfo_review.md B2.
    return "#{grouped(scaled.round(0, half: :up).to_i)} #{name}" if scaled >= 1_000

    # 1.25 is said as 1.25; 12.8559 is still 12.9. A firm that asked for 0 or 2 decimals gets just that
    decimals = 2 if decimals == 1 && scaled.round(1) != scaled && scaled.round(2) == scaled
    "#{scaled.round(decimals, half: :up).to_s('F').then { |text| fixed(text, decimals) }} #{name}"
  end

  def grouped(integer) = integer.to_s.reverse.scan(/\d{1,3}/).join(",").reverse

  # "4.2" at 1 decimal, "4.20" at 2, "4" at 0
  def fixed(text, decimals)
    whole, fraction = text.split(".")
    decimals.zero? ? whole : "#{whole}.#{fraction.to_s.ljust(decimals, '0')[0, decimals]}"
  end

  # Below a thousand, or a thousand-and-something: whole rupees with the usual grouping
  def plain(number)
    grouped(number.round(0, half: :up).to_i)
  end
end
