# ⑤ Default: interest stops counting as income from a date (H55). What was counted and never received by then is taken out
# of income in that month; the borrower still owes all of it. Portfolio income is made only from money received, so it
# doesn't change.
# amount_cents keeps the interest taken back and principal_cents the principal owed on the date. The Income tab works both
# out again from the dates, with the same class.
# Worked examples H54, H55, X35 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class Default
    def self.check(decision)
      loan = decision.loan
      problem = date_problem(loan, decision.effective_on)
      return [problem] if problem

      # Fixed here, so the approver sees the figures as they stand now and the decider saves the same ones
      decision.assign_attributes(amount_cents: LoanNonAccrual.reversal(loan, decision.effective_on).total,
                                 principal_cents: LoanIncomeStatement.principal_at(loan, decision.effective_on))
      []
    end

    def self.apply(decision, user:)
      loan = decision.loan
      # The decider refreshes the position next, and accrued interest becomes nothing
      loan.update!(credit_status: "default", non_accrual_from: decision.effective_on)
      LoanCreditSuggester.after_decision(loan)
    end

    # Why interest can't stop on that date, or nil
    def self.date_problem(loan, date)
      lent = loan.loan_draws.map(&:drawn_on).min
      return "No money has been lent on this loan yet" if lent.nil?

      # After an earlier default ended: two can't overlap
      first = [lent, *loan.non_accrual_periods.filter_map(&:last)].max
      if date.nil? then "Choose the date interest stops counting"
      elsif date < first || date > Time.zone.today then "Choose a date from #{I18n.l(first)} to today"
      elsif LoanReceiptPoster.period_closed?(loan, date) then LoanReceiptPoster.period_refusal(loan, date)
      end
    end
    private_class_method :date_problem
  end
end
