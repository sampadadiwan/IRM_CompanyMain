# ⑤ Mail for LoanCreditNotifier: a credit decision waits for approval, or a covenant is breached. No borrower or amount in
# the subject. Worked examples H48, H49, H55–H57 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditMailer < ApplicationMailer
  helper LoansHelper

  def approval_needed
    @loan = firm_loan
    @decision = LoanCreditDecision.where(entity_id: @entity.id, loan_id: @loan.id).find(params[:decision_id])
    send_mail(subject: "A loan decision is waiting for approval: #{@loan.fund.name}")
  end

  def covenant_breached
    @loan = firm_loan
    @test = LoanCovenantTest.joins(:loan_covenant).where(entity_id: @entity.id, loan_covenants: { loan_id: @loan.id }).find(params[:test_id])
    @covenant = @test.loan_covenant
    send_mail(subject: "A loan covenant is breached: #{@loan.fund.name}")
  end

  private

  def firm_loan = Loan.where(entity_id: @entity.id).find(params[:record_id])
end
