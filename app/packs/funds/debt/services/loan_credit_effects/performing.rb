# ⑤ Back to Performing. From Watch only the label changes. From Default everything overdue must be paid first, and interest
# counts again from the day it is approved (E49): earlier months, and closed periods, keep their figures. Interest earned
# while in default and not received stays out until it arrives (LoanNonAccrual#held).
# Worked example E49 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class Performing
    def self.check(decision)
      loan = decision.loan
      today = Time.zone.today
      # Always the day it takes effect, not the day it was asked for: the check runs again on approval
      decision.effective_on = today
      return [] if loan.credit_status == "watch"

      # Closed on its last day, so interest can only count again from tomorrow
      closed = LoanReceiptPoster.period_refusal(loan, today)
      return [closed] if closed

      late = overdue(loan, today)
      return [] if late.none?

      ["#{FundLedgerFormat.money(late.sum(&:unpaid_cents), loan.currency)} is still overdue. The loan can return to Performing once it is paid"]
    end

    def self.apply(decision, user:)
      loan = decision.loan
      loan.update!(credit_status: "performing", non_accrual_from: nil)
      LoanCreditSuggester.after_decision(loan)
    end

    # From the payments themselves: the loan's own figure can be a day old
    def self.overdue(loan, today)
      loan.loan_dues.live.where(state: %w[open part], due_on: ...today).select { |due| due.unpaid_cents.positive? }
    end
    private_class_method :overdue
  end
end
