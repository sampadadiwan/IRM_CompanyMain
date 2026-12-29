# ② Mail for LoanApprovalNotifier: a loan's terms wait for approval. No borrower or amount in the subject.
# Worked examples H6, H16 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanApprovalMailer < ApplicationMailer
  helper LoansHelper

  def approval_needed
    @loan = Loan.where(entity_id: @entity.id).find(params[:record_id])
    @version = LoanTermsVersion.where(entity_id: @entity.id, investment_instrument_id: @loan.investment_instrument_id).find(params[:version_id])
    send_mail(subject: "Loan terms are waiting for approval: #{@loan.fund.name}")
  end
end
