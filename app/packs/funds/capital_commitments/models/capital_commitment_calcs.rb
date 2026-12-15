class CapitalCommitmentCalcs < FundRatioCalcs
  delegate :ratio_formulas, to: :@capital_commitment

  def initialize(capital_commitment, end_date)
    @capital_commitment = capital_commitment
    @model = @capital_commitment
    @end_date = end_date
    super()
  end

  def ratio_formula_level
    "Folio"
  end

  # FP-G8: the entry one of the folio's value lines (Portfolio FMV, Cash In Hand, Net Current Assets, Estimated Carry)
  # is read from: the folio's latest non-cumulative entry of that name on or before the end date.
  # Cumulative entries are always on fund level so we should not need to search with false here but its here for safety.
  # The last account entry will have the cumulative amount as we'll make sure of it by generating it using a fund formula
  # @return [AccountEntry, nil]
  def value_entry(name)
    value_entry_scope(name).where(reporting_date: ..@end_date).order(reporting_date: :asc).last
  end

  # FP-G8 / review finding 1: the entries of that name value_entry picks from, before the date cut (RatioParts reads the
  # later-dated ones from this same scope)
  # @return [ActiveRecord::Relation<AccountEntry>]
  def value_entry_scope(name)
    @capital_commitment.account_entries.where(name:, cumulative: false)
  end

  # FP-G8: the folio's paid in: verified remittances, by the call's remittance date
  # @return [ActiveRecord::Relation<CapitalRemittance>]
  def collected_remittances
    @capital_commitment.capital_remittances.verified.where(paid_in_date_column => ..@end_date)
  end

  # FP-G8: the folio's distributions: completed payments, by payment date
  # @return [ActiveRecord::Relation<CapitalDistributionPayment>]
  def completed_distribution_payments
    @capital_commitment.capital_distribution_payments.completed.where(payment_date: ..@end_date)
  end

  def fmv_cents
    @fmv_cents ||= value_entry("Portfolio FMV")&.amount_cents || 0
  end

  def cash_in_hand_cents
    @cash_in_hand_cents ||= value_entry("Cash In Hand")&.amount_cents || 0
  end

  def net_current_assets_cents
    @net_current_assets_cents ||= value_entry("Net Current Assets")&.amount_cents || 0
  end

  def estimated_carry_cents
    @estimated_carry_cents ||= value_entry("Estimated Carry")&.amount_cents || 0
  end

  def collected_cents
    @collected_cents ||= collected_remittances.sum(:collected_amount_cents)
  end

  def distribution_cents
    @distribution_cents ||= distribution_cents_of(completed_distribution_payments)
  end

  def dpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    dc = distribution_cents
    dc, cc = apply_static_formulas('DPI', dc, cc, use_tracking_currency, ratio_formula_level, label: label)
    cc.positive? ? (dc / cc.to_f) : 0
  end

  def rvpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    total_val = fmv_cents + cash_in_hand_cents + net_current_assets_cents
    total_val, cc = apply_static_formulas('RVPI', total_val, cc, use_tracking_currency, ratio_formula_level, label: label, fmv: fmv_cents)
    cc.positive? ? (total_val / cc.to_f) : 0
  end

  def tvpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    dc = distribution_cents
    rv = fmv_cents + cash_in_hand_cents + net_current_assets_cents

    numerator = dc + rv
    numerator, cc = apply_static_formulas('TVPI', numerator, cc, use_tracking_currency, ratio_formula_level, label: label, fmv: fmv_cents)
    cc.positive? ? (numerator / cc.to_f) : 0
  end

  def fmv_on_date
    @fmv_on_date ||= value_entry("Portfolio FMV")&.amount_cents || 0
  end

  def xirr(net_irr: false, return_cash_flows: false, adjustment_cash: 0, scenarios: nil, use_tracking_currency: false, label: nil, not_defined_as_nil: false)
    super(model: @capital_commitment, net_irr:, return_cash_flows:, adjustment_cash:, scenarios:, use_tracking_currency:, label: label, level: ratio_formula_level, not_defined_as_nil:)
  end
end
