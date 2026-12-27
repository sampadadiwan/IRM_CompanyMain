# ⑥ A loan's figures in its fund's currency, for the Loan book's totals. Each loan keeps its own currency; the holding
# converts what was paid at the rate of each purchase, while the book shows today's figure at the latest accepted rate.
# Worked examples H17 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanFundCurrency
  def initialize(fund, on: Time.zone.today)
    @fund = fund
    @on = on
    @rates = {}
  end

  # nil when the fund accepts no rate for the currency, so callers can say so instead of adding up a wrong total
  def convert(cents, currency)
    return cents.to_d if currency == @fund.currency || cents.to_d.zero?

    found = rate(currency)
    found && (cents.to_d * found).round(2)
  end

  # @param by_currency [Hash{String => Numeric}] cents per currency
  # @return [BigDecimal] in the fund's currency, leaving out currencies without a rate (see missing)
  def total(by_currency) = by_currency.sum(0.to_d) { |currency, cents| convert(cents, currency) || 0 }

  # Currencies asked for that have no accepted rate
  def missing = @rates.select { |_, found| found.nil? }.keys

  private

  # One lookup per currency. store: false, because these screens open with a GET and must not save a derived rate
  def rate(currency)
    return @rates[currency] if @rates.key?(currency)

    @rates[currency] = FxRateResolver.lookup(entity_id: @fund.entity_id, from: currency, to: @fund.currency, as_of: @on,
                                             policy: SourcePolicy.for(@fund), store: false)&.rate&.to_d
  end
end
