# ⑤ Every morning: a test date that has passed with no result is listed as missing, never as a pass, and the covenant
# moves on to its next test. Recording the result later fills the gap. Running it again changes nothing.
# Worked example E50 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantMonitor
  # @param funds [Array<Fund>] the firm's funds with loans switched on
  # @return [Integer] results listed as missing
  def self.call(funds, on:) = new(funds, on).call

  def initialize(funds, on)
    @funds = funds
    @on = on
  end

  def call
    # Money is out: before that there is nothing to test, and a closed loan has no promises left. On the test date itself
    # there is still time
    loans = Loan.where(fund_id: @funds.map(&:id), status: "active")
    due = LoanCovenant.where(loan_id: loans.select(:id), ended_on: nil, next_test_on: ...@on)
    due.includes(:loan).find_each.sum { |covenant| mark(covenant) }
  end

  private

  # One covenant that fails is reported and the rest carry on
  def mark(covenant)
    missed = 0
    covenant.loan.with_lock do
      # A result may have been saved a moment ago
      covenant.reload
      lent_on = covenant.loan.loan_draws.minimum(:drawn_on)
      # Usually once; more when the job hasn't run for a while
      while covenant.ended_on.nil? && covenant.next_test_on && covenant.next_test_on < @on
        # A date from before the money went out was never a test
        missed += 1 if lent_on && covenant.next_test_on >= lent_on && miss(covenant, covenant.next_test_on)
        covenant.update!(next_test_on: LoanCovenantRecorder.next_test_after(covenant, covenant.next_test_on))
      end
    end
    missed
  rescue StandardError => e
    ErrorReport.notify(e, source: "LoanCovenantMonitor", entity_id: covenant.entity_id, loan_covenant_id: covenant.id)
    0
  end

  def miss(covenant, date)
    return if covenant.loan_covenant_tests.exists?(test_on: date, current: true)

    # No user: nobody recorded it
    covenant.loan_covenant_tests.create!(entity_id: covenant.entity_id, test_on: date, current: true, result: "missing")
    covenant.loan.audits.create!(action: "update", audited_changes: { "Covenant result missing" => [nil, "#{covenant.name}, #{I18n.l(date)}"] }, comment: "Covenant result missing")
  end
end
