module AllocationReview
  # An amount as a person types it, in cents, with how far off a figure may be and still be "the same":
  #   "2,31,50,000"  → 2,31,50,000.00, within 1.00
  #   "2.31 crore"   → 2,31,00,000.00, within 50,000 (half of the last digit they typed)
  #   "1 crore"      → 1,00,00,000.00, within 1,00,000: half of that digit is 50 lakh, far too wide to call
  #                    two figures the same, so never more than a hundredth of the amount
  class TypedAmount
    UNITS = { "crore" => 10_000_000, "crores" => 10_000_000, "cr" => 10_000_000, "lakh" => 100_000, "lakhs" => 100_000, "lac" => 100_000,
              "million" => 1_000_000, "mn" => 1_000_000, "m" => 1_000_000, "billion" => 1_000_000_000, "bn" => 1_000_000_000,
              "thousand" => 1_000, "k" => 1_000 }.freeze

    # Words before the number ("about", "Rs."), a currency sign, the number, its unit, and "/-" as written in India.
    # "Rs." is taken as a word with its dot, so that dot is never read as a decimal point.
    PATTERN = %r{\A(?<minus>[-(]?)\s*(?:[a-z]++\.?\s*)*+\p{Sc}?\s*(?<minus2>[-(]?)\s*(?<number>\d[\d,]*(?:\.(?<places>\d+))?)\s*(?<unit>[a-z]+|%)?\)?\.?(?:/-)?\z}i
    MAX_LENGTH = 60
    # The most a figure may be off and still be called the same, as a share of it
    MAX_SHARE = BigDecimal("0.01")

    attr_reader :cents, :tolerance_cents

    # @param subunit [Integer] how many of the stored unit make one of the typed unit: 100 for rupees (paise),
    #   1 for yen, which has no smaller unit, and 1 for a percentage, which is stored as it is written
    # @param percentage [Boolean] the figure is a percentage: "12.5" means 12.5%, right to the digits typed
    # @return [TypedAmount, nil] nil when the text holds no one clear number
    def self.parse(text, subunit: 100, percentage: false)
      match = text.to_s.strip.truncate(MAX_LENGTH, omission: "").match(PATTERN)
      return nil unless match

      word = match[:unit].to_s.downcase
      # A percentage has no crores, and an amount has no "%"
      unit = word.empty? || (percentage && word == "%") ? 1 : UNITS[word]
      return nil if unit.nil? || (percentage && unit != 1)

      negative = match[:minus].present? || match[:minus2].present?
      new(BigDecimal(match[:number].delete(",")), unit, places: match[:places].to_s.size, subunit:, negative:, percentage:)
    end

    # @param places [Integer] decimal places as typed: "2.50 crore" is more exact than "2.5 crore"
    def initialize(number, unit, places:, subunit:, negative:, percentage:)
      @cents = number * unit * subunit * (negative ? -1 : 1)
      # Half of the last digit typed
      @half_digit = BigDecimal(unit) * subunit / (10**places) / 2
      # Only a figure given in crores or millions, or a percentage, is taken as rounded; plain digits are meant exactly
      @rounded = percentage || unit != 1
      @tolerance_cents = @rounded ? [@half_digit, @cents.abs * MAX_SHARE].min : BigDecimal(subunit)
    end

    def rounded? = @rounded

    # Typed so roughly that this gap may be nothing but the rounding: "1 crore" beside 1.40 crore
    def too_rough_for?(gap) = @rounded && gap.abs > @tolerance_cents && gap.abs <= @half_digit
  end
end
