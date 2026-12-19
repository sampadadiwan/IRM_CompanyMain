# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/util"

# Finds the figures and dates in a sentence and says whether a set of facts backs each one (the number half of JarvisReviewVerifier).
#
# A figure is read the way a person writes it, so the fact's raw number can be compared with the words:
#   "₹4,20,00,000.00", "$17,640", "17640"   Indian and international grouping both: the commas are dropped
#   "4.2 crore", "42 lakh", "1.5 million"    a scale word multiplies; the writer rounded, so the fact must be within half a unit of the last digit written
#   "12%", "14 days", "two investors"        the unit word is not compared, the number is. Spelled-out numbers two to twenty count too ("one" does not: "no one")
# A date ("30 Mar 2025", "Mar 30", "2025-03-30", "30/03/2025") is checked against the date facts the sentence cites, never as a pair of numbers.
# Numbers glued to letters (f3, 5th) and the fact ids themselves are not figures.
module JarvisReviewNumbers
  SCALES = { "crore" => 10**7, "crores" => 10**7, "cr" => 10**7, "lakh" => 10**5, "lakhs" => 10**5, "lac" => 10**5, "lacs" => 10**5,
             "million" => 10**6, "mn" => 10**6, "billion" => 10**9, "bn" => 10**9, "thousand" => 10**3, "k" => 10**3 }.freeze
  WORDS = %w[two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty]
          .each_with_index.to_h { |word, index| [word, index + 2] }.freeze
  MONTHS = %w[jan feb mar apr may jun jul aug sep oct nov dec].freeze
  # Whole month words only, and "May" only capitalised: "5 may need attention" is not a date
  MONTH = /(?<month>jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|(?-i:May)|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\b\.?/i
  DATE_PATTERNS = [
    /(?<![\d-])(?<y>\d{4})-(?<m>\d{2})-(?<d>\d{2})(?!\d)/,
    %r{(?<![\d/.-])(?<a>\d{1,2})[/.-](?<b>\d{1,2})[/.-](?<y>\d{4}|\d{2})(?!\d)},
    /\b(?<d>\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?#{MONTH}\.?(?:,?\s*(?<y>\d{4}))?\b/i,
    /\b#{MONTH}\s+(?<d>\d{1,2})(?:st|nd|rd|th)?\b(?:,?\s*(?<y>\d{4}))?/i
  ].freeze
  NUMBER = /(?<![\w.])(?<int>\d+(?:,\d{2,3})*)(?:\.(?<dec>\d+))?(?:\s*(?<scale>crores?|cr|lakhs?|lacs?|million|mn|billion|bn|thousand|k)(?![\p{L}\d]))?(?![\p{L}\d])/i
  FACT_ID = /\b[fg]\d+\b/
  # Sentences that tell the reader to buy, sell or invest. A review reports; it never recommends (owner rule 2026-12-19).
  RECOMMENDATION = /\b(?:recommend(?:s|ed|ation|ations)?|we advise|you should (?:buy|sell|invest|redeem|exit|increase|reduce|hold)|buy more|sell (?:the|your|this|it)|(?:increase|reduce|cut) (?:the |your )?(?:allocation|exposure|position|stake))\b/i

  # value: the number in major units; decimals: how many were written; scale: the multiplier (nil for none)
  Figure = Struct.new(:text, :value, :decimals, :scale, keyword_init: true)
  # month and day always; year only when the sentence gave one; ambiguous: a numeric d/m or m/d date reads either way
  Day = Struct.new(:month, :day, :year, keyword_init: true)

  module_function

  # @return [Array(Array<Figure>, Array<Array<Day>>)] the figures, and the dates (each date as the readings it could have)
  def scan(text)
    rest = text.to_s.gsub(FACT_ID, " ")
    dates = []
    DATE_PATTERNS.each do |pattern|
      rest = rest.gsub(pattern) do
        match = Regexp.last_match
        readings = readings_of(match)
        dates << readings if readings.any?
        " "
      end
    end
    [figures_of(rest), dates]
  end

  # @return [Array<Figure>]
  def figures(text) = scan(text).first

  # @return [Array<BigDecimal>] every number a fact (raw value or text) can back
  def fact_numbers(fact)
    value = fact[:value]
    return [] if fact[:unit] == "date"

    base = value.is_a?(Numeric) ? [value.to_s.to_d] : figures(value.to_s).map { |figure| figure_value(figure) }
    # A figure has no sign in a sentence's number scan ("a loss of 1.0", "-1.0"): a negative fact (EBITDA -1.0) is backed by its magnitude too
    base += base.map(&:abs)
    base + figures(fact[:label].to_s).map { |figure| figure_value(figure) }
  end

  # @return [Array<Date>] the dates a fact stands for: a date fact's value and, for any fact, the day its data is as of
  def fact_dates(fact)
    [fact[:unit] == "date" ? fact[:value] : nil, fact[:as_of]].filter_map { |iso| Date.iso8601(iso.to_s) rescue nil } # rubocop:disable Style/RescueModifier
  end

  # @param figure [Figure]
  # @param numbers [Array<BigDecimal>] what the facts back
  def backed?(figure, numbers)
    wanted = figure.value
    numbers.any? do |number|
      if figure.scale
        (number - wanted).abs <= (BigDecimal("0.5") * (BigDecimal(10)**-figure.decimals) * figure.scale) + BigDecimal("1e-9")
      else
        number.round(figure.decimals) == wanted || number.truncate(figure.decimals) == wanted
      end
    end
  end

  # @param readings [Array<Day>] the ways one date in the sentence can be read
  # @param dates [Array<Date>] the dates the facts stand for
  def date_backed?(readings, dates)
    readings.any? do |day|
      dates.any? { |date| date.month == day.month && date.day == day.day && (day.year.nil? || date.year == day.year) }
    end
  end

  def figure_value(figure) = figure.value

  def figures_of(text)
    found = text.to_enum(:scan, NUMBER).map do
      match = Regexp.last_match
      mantissa = "#{match[:int].delete(',')}#{".#{match[:dec]}" if match[:dec]}".to_d
      scale = match[:scale] && SCALES.fetch(match[:scale].downcase)
      Figure.new(text: match[0].strip, value: scale ? mantissa * scale : mantissa, decimals: match[:dec].to_s.size, scale: scale)
    end
    found + text.scan(/\b(#{WORDS.keys.join('|')})\b/i).map { |(word)| Figure.new(text: word, value: WORDS.fetch(word.downcase).to_d, decimals: 0, scale: nil) }
  end

  # The readings of one regexp match: a named month is one reading; "3/4/2025" is day-first and month-first
  def readings_of(match)
    names = match.names
    return [Day.new(month: match[:m].to_i, day: match[:d].to_i, year: match[:y].to_i)] if names.include?("m") && names.include?("d")
    return [Day.new(month: MONTHS.index(match[:month][0, 3].downcase) + 1, day: match[:d].to_i, year: match[:y]&.to_i)] if names.include?("month")

    year = match[:y].to_i
    year += 2000 if year < 100
    [Day.new(month: match[:b].to_i, day: match[:a].to_i, year: year), Day.new(month: match[:a].to_i, day: match[:b].to_i, year: year)]
      .select { |day| day.month.between?(1, 12) && day.day.between?(1, 31) }
  end
end
