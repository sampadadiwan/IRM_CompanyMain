# frozen_string_literal: true

# Which of a fund's entry names is the carry it has built up (fund_fees, view carry).
#
# A real waterfall is kept step by step: realised, unrealised and total, for the LP and the GP, catch up, return of capital, and uploaded copies. Which of
# them is the carry owed to the manager is the firm's to say, so none is picked or added: only a name CapHive reads itself, or a plain "Carry", is.
class FundFeeCarryNames
  PAID = /\b(paid|payment|distributed)\b/i
  # Copies over a period, statement lines and rates
  NOT_AN_AMOUNT = /\A(?:fs|quarterly|ytd|since inception)\b|\b(?:rate|percent|percentage|payable|opening|gst|tax|tds)\b|%/i
  # What may stand beside "carry" in a plain name
  BESIDE = /\b(?:total|accrued|balance|closing|estimated|fund|the)\b/i

  # @param data [FundFeeData]
  def initialize(data)
    @data = data
  end

  # @return [String, nil] the one name that is the carry
  def of(fund)
    (@of ||= {}).fetch(fund) do
      like = candidates(fund)
      plain = like.select { |name| name.gsub(FundFeeNames::CARRY, " ").gsub(BESIDE, " ").scan(/[[:alnum:]]/).empty? }
      @of[fund] = like.find { |name| name.casecmp?(FundFeeNames::ESTIMATED_CARRY) } || (plain.first if plain.one?) || (like.first if like.one? && plain.empty?)
    end
  end

  # The names it can't be decided between
  def unknown(fund) = of(fund) ? [] : candidates(fund)

  # Names like the carry's that are not in the figure
  def others(fund) = of(fund) ? candidates(fund) - [of(fund)] : []

  # The names under which carry is said to have been paid
  def paid(fund) = names(fund).select { |name| name.match?(FundFeeNames::CARRY) && name.match?(PAID) && !name.match?(NOT_AN_AMOUNT) }

  private

  def names(fund) = @data.names.fetch(fund, [])
  def candidates(fund) = (@candidates ||= {})[fund] ||= names(fund).select { |name| name.match?(FundFeeNames::CARRY) && !name.match?(PAID) && !name.match?(NOT_AN_AMOUNT) }
end
