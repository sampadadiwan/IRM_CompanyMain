# ⑤ What the fund says a loan is worth: the price of one unit of its holding, read and saved as an ordinary manual
# Valuation, so the holding, fund value and ratios follow by themselves. Amounts are for this loan's units, in its currency.
# A price belongs to the instrument, so every fund holding it is revalued: LoanHolders lists them first.
# Worked examples H56, H57 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanHoldingPrice
  # A saved price keeps 8 decimals of a cent, so the value can differ from the one approved by a fraction of a rupee
  VALUE_TOLERANCE = 100

  def initialize(loan)
    @loan = loan
  end

  # The price the holding uses today, or nil when it was never priced
  def current
    PriceResolver.lookup(instrument: @loan.investment_instrument, owner: @loan.portfolio_company, as_of: Time.zone.today, policy: SourcePolicy.for(@loan.fund))&.valuation
  end

  def value_cents(units) = (units * current&.per_share_value_cents.to_d).round(2)

  def per_unit(value_cents, units) = (value_cents.to_d / units).round(8)

  # A price saved for an earlier date than the latest one would change nothing, without saying so
  def refusal(on)
    later = current&.valuation_date
    "A value dated #{I18n.l(later)} is already saved. Use that date or a later one" if later && on && later > on
  end

  # Saving revalues every holding of the instrument in the firm, inside this transaction. A price typed for the same date
  # is replaced, and its old figure stays in the audit trail
  # @return [Valuation]
  def save!(value_cents, units:, on:)
    valuation = Valuation.find_or_initialize_by(owner: @loan.portfolio_company, entity_id: @loan.entity_id, investment_instrument_id: @loan.investment_instrument_id,
                                                valuation_date: on, source: "manual")
    valuation.update!(per_share_value_cents: per_unit(value_cents, units))
    valuation
  end

  # After commit: revaluing a holding reports no failure of its own, so a wrong one would go unnoticed
  def check(value_cents)
    worth = @loan.aggregate_portfolio_investment&.reload&.instrument_currency_fmv_cents.to_d
    return if (worth - value_cents).abs <= VALUE_TOLERANCE

    ErrorReport.notify(StandardError.new("Loan #{@loan.id}: the holding is worth #{worth}, not the #{value_cents} approved"), entity_id: @loan.entity_id, loan_id: @loan.id)
  end
end
