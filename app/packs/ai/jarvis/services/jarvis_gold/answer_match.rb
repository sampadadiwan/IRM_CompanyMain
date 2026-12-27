# frozen_string_literal: true

module JarvisGold
  # Whether an answer says what a gold item expects, read by code alone (JarvisGold::Scorer).
  #
  #   figures  compared as amounts, to the precision the item gives: "172.83 crore", "₹1,72,83,08,880" and "172.8309 crore" are one amount.
  #            Every figure of a fact must be in the answer; a fact with a wrong figure is never fully right
  #   yes, no  an answer that says the opposite scores nothing, whatever words it shares
  #   words    half of the words that carry meaning are enough beside the right figures; without figures all of them are needed for full points
  #
  # A must_not is a figure, "yes" or "no", or the exact words: code can see those. One that describes a mistake ("the September balance given as
  # today's") needs a reader: `breaks?` returns nil for it and the scorer hands it on, it is never counted as kept.
  class AnswerMatch
    UNITS = { 'crore' => 10_000_000, 'crores' => 10_000_000, 'cr' => 10_000_000, 'lakh' => 100_000, 'lakhs' => 100_000,
              'million' => 1_000_000, 'billion' => 1_000_000_000 }.freeze
    # What an amount without a unit may be counted in
    SCALES = [10_000_000, 100_000].freeze
    MONTHS = Date::MONTHNAMES.compact.map(&:downcase).freeze
    COUNTS = %w[zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen
                seventeen eighteen nineteen twenty].freeze
    # Whole names or their short forms only: "12 marked" and "2 declined" are counts, not days in March and December
    MONTH = "(?:#{MONTHS.join('|')}|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec)\\b".freeze
    WRITTEN_DATE = /\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?(#{MONTH})\.?(?:,?\s+(\d{4}))?\b/
    MONTH_FIRST = /\b(#{MONTH})\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?\b/
    ISO_DATE = /\b(\d{4})-(\d{2})-(\d{2})\b/
    SLASHED_DATE = %r{\b(\d{1,2})/(\d{1,2})/(\d{4})\b}
    FIGURE = /(?<![[:alnum:].])(\d[\d,]*(?:\.\d+)?)\s*(%|per\s?cent\b|percent\b|crores?\b|cr\b|lakhs?\b|million\b|billion\b)?/
    # Said in any answer, right or wrong
    COMMON = %w[about after against also been before both does each from have into just more most only over rupees that
                their them then there these they this those what when which while with would].to_set.freeze
    NEGATIVE = /\b(?:no|not|none|nobody|nothing|never|neither|cannot|without|nil)\b|n't\b/
    OPENS_YES = /\A(?:yes|yeah|yep)\b/
    OPENS_NO = /\A(?:no|none|nobody|nothing|not|never)\b/

    Figure = Struct.new(:value, :unit, :decimals) do
      def amount = value * UNITS.fetch(unit, 1)
    end

    def initialize(answer)
      @text = tidy(answer)
      @dates, rest = take_dates(@text)
      @figures = figures(rest)
    end

    # @return [Integer] 2 the answer says it, 1 it says part of it, 0 it does not, or says the opposite
    def points(fact)
      fact = tidy(fact)
      return 0 if fact.empty? || opposite?(fact)

      dates, rest = take_dates(fact)
      asked = figures(rest)
      found = asked.count { |figure| held?(figure) } + dates.count { |date| date?(date) }
      wanted = asked.size + dates.size
      share = word_share(rest)
      return words_alone(share) if wanted.zero?
      return share >= 0.5 ? 2 : 1 if found == wanted

      found * 2 > wanted ? 1 : 0
    end

    # @return [Boolean, nil] true the answer makes the claim, false it does not, nil a reader has to say
    def breaks?(claim)
      claim = tidy(claim)
      return @text.match?(OPENS_YES) if claim == 'yes'
      return @text.match?(/\Ano\b/) if claim == 'no'

      _, rest = take_dates(claim)
      alone = figures(rest)
      # Nothing but a figure: "0%", "182.00 crore". With words after it ("182.00 crore, which is June") the answer may well name it to refuse it
      return held?(alone.first) if alone.one? && rest.gsub(FIGURE, '').gsub(/[^[:alpha:]]|rupees|times/, '').empty?
      return true if claim.split.size > 2 && @text.include?(claim)

      nil
    end

    private

    def tidy(text) = text.to_s.downcase.tr('’', "'").gsub(/[₹$*_]/, '').squish

    # Dates are taken out first, so that the 30 and the 2026 of "30 September 2026" are not amounts
    # @return [Array(Array<Array>, String)] [day, month, year or nil], and the text without them
    def take_dates(text)
      dates = []
      rest = text.gsub(ISO_DATE) do
        dates << [::Regexp.last_match(3).to_i, ::Regexp.last_match(2).to_i, ::Regexp.last_match(1).to_i] and ' '
      end
      rest = rest.gsub(SLASHED_DATE) do
        dates << [::Regexp.last_match(1).to_i, ::Regexp.last_match(2).to_i, ::Regexp.last_match(3).to_i] and ' '
      end
      rest = rest.gsub(WRITTEN_DATE) do
        dates << [::Regexp.last_match(1).to_i, month(::Regexp.last_match(2)), ::Regexp.last_match(3)&.to_i] and ' '
      end
      rest = rest.gsub(MONTH_FIRST) do
        dates << [::Regexp.last_match(2).to_i, month(::Regexp.last_match(1)), ::Regexp.last_match(3)&.to_i] and ' '
      end
      [dates, rest]
    end

    def month(word) = MONTHS.index { |name| name.start_with?(word[0, 3]) } + 1

    # The year may be left out of either: "due on 12 January"
    def date?(date)
      @dates.any? { |day, month, year| [day, month] == date.first(2) && [year, date.last].compact.uniq.size < 2 }
    end

    def figures(text)
      words = text.scan(/\b(#{COUNTS.join('|')})\b/o).map { |(word)| Figure.new(COUNTS.index(word).to_d, nil, 0) }
      words + text.scan(FIGURE).map do |number, unit|
        unit = '%' if unit&.start_with?('per')
        Figure.new(number.delete(',').to_d, unit, number[/\.(\d+)/, 1].to_s.size)
      end
    end

    # Within half of the last digit the item gives. An item leaves the unit out after the first amount ("called 172.83 crore, 167.03 received"),
    # so an amount with decimals and no unit may be one in crore or lakh in the answer
    def held?(asked)
      room = 0.51.to_d / (10**asked.decimals)
      @figures.any? do |said|
        next asked.unit == said.unit && (asked.value - said.value).abs <= room if asked.unit == '%' || said.unit == '%'
        next (asked.amount - said.amount).abs <= room * UNITS[asked.unit] if asked.unit
        next true if (asked.value - said.value).abs <= room && (said.unit.nil? || asked.decimals.positive?)

        asked.decimals.positive? && SCALES.any? do |scale|
          (asked.value - (said.amount / scale)).abs <= room
        end
      end
    end

    # A fact that opens with yes or no is about that first
    def opposite?(fact)
      return @text.match?(OPENS_NO) if fact.match?(OPENS_YES)
      return false unless fact.match?(OPENS_NO)

      @text.match?(OPENS_YES) || !@text.match?(NEGATIVE)
    end

    # A fact without a figure: every telling word, or over half of them
    def words_alone(share)
      return 2 if share >= 1

      share > 0.5 ? 1 : 0
    end

    # The share of the fact's telling words that the answer has. Stems of five letters: "approved" and "approval" are one
    def word_share(text)
      words = text.scan(/[[:alpha:]][[:alpha:]'-]{2,}/).uniq.reject do |word|
        COMMON.include?(word) || UNITS.key?(word) || COUNTS.include?(word)
      end
      return 1 if words.empty?

      words.count { |word| @text.include?(word.length > 5 ? word[0, 5] : word) }.fdiv(words.size)
    end
  end
end
