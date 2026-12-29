# ⑦ Loan interest receivable in a fund's value and return ratios, in the fund's currency: what the last close saved, less
# interest and fees received since. Before a fund's first close, and for funds without loans, it is 0, so nothing changes
# for them (H69). Cash received since is in Cash In Hand, so leaving it here too would count it twice.
# The fund's own switch is asked first: a fund without loans never reads a loan table.
# Worked examples H69, E57, E59 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
module LoanInterestInValue
  module_function

  # @return [Numeric] cents; the Integer 0 when there is none
  def cents(fund, date)
    return 0 if fund.nil? || date.nil? || !fund.feature_enabled?(:enable_loans)

    close = LoanPeriodClose.locked.where(fund_id: fund.id, period_to: ..date).order(:period_to).last
    return 0 if close.nil?

    figures = close.loan_period_figures.pluck(:loan_id, :receivable_fund_cents, :exchange_rate)
    since = received_since(figures.map(&:first), close.period_to, date)
    # Money for a later payment can be more than what was receivable then
    figures.sum { |loan_id, receivable, rate| [receivable - (since.fetch(loan_id, 0) * (rate || 1)), 0].max }.round
  end

  def received_since(loan_ids, closed_to, date)
    return {} if date.to_date <= closed_to

    LoanReceiptMatch.live.where(loan_receipts: { loan_id: loan_ids, received_on: (closed_to + 1)..date }).group("loan_receipts.loan_id")
                    .sum("loan_receipt_matches.interest_cents + loan_receipt_matches.fee_cents")
  end
end
