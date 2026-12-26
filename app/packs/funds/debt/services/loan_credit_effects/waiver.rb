# ⑤ An approved waiver: the lender accepts one failed result until a date. The result stays a breach on record, and the
# next test is judged as usual (S3, S4). LoanCreditDecider calls this inside the decision's and the loan's locks.
# Worked examples H49, E44 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class Waiver
    # @return [Array<String>] why it can't be asked for or approved
    def self.check(decision)
      # Read again: the result may have been corrected while this waited for approval
      test = LoanCovenantTest.joins(:loan_covenant).find_by(id: decision.loan_covenant_test_id, loan_covenants: { loan_id: decision.loan_id })
      return ["Choose the breach to waive"] if test.nil?
      return ["This result has been corrected, so there is nothing to waive"] unless test.current
      return ["Only a breach can be waived"] unless test.result == "breach"

      [date_problem(decision.until_on, test), ("Say why the breach is being waived" if decision.reason.blank?)].compact
    end

    def self.apply(decision, user:)
      problems = check(decision)
      raise Refused, problems.to_sentence if problems.any?

      test = decision.loan_covenant_test.reload
      test.update!(waived_until: decision.until_on)
      note = "#{test.loan_covenant.name}, #{I18n.l(test.test_on)}: waived to #{I18n.l(decision.until_on)}. #{decision.reason}"
      decision.loan.audits.create!(action: "update", user:, audited_changes: { "Breach waived" => [nil, note] }, comment: "Breach waived")
      # A Watch suggested for this breach has nothing left to stand on. Runs once the decision is saved and its locks are gone
      LoanCreditSuggester.after_decision(decision.loan)
    end

    def self.date_problem(until_on, test)
      if until_on.nil? then "Enter the date the waiver ends"
      elsif until_on < Time.zone.today then "The waiver must end today or later"
      elsif test.waived_until && test.waived_until >= until_on then "This breach is already waived to #{I18n.l(test.waived_until)}. Choose a later date to extend it"
      end
    end
    private_class_method :date_problem
  end
end
