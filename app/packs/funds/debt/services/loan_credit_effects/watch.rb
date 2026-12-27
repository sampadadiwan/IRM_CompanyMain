# ⑤ Watch: the fund keeps an eye on the loan. Only the label changes; needs no approval (S11).
# Worked example H48 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class Watch
    def self.check(decision)
      return ["Only a performing loan can be moved to Watch"] unless decision.loan.credit_status == "performing"

      # Moved the day someone says so
      decision.effective_on = Time.zone.today
      []
    end

    def self.apply(decision, user:)
      loan = decision.loan
      loan.update!(credit_status: "watch")
      # Another suggestion about the same loan may have lost its point
      LoanCreditSuggester.after_decision(loan)
    end
  end
end
