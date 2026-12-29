# ⑦ Mail for LoanCloseNotifier: closing or reopening a period waits for approval. No amount in the subject.
# Worked examples H63, E55 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanCloseMailer < ApplicationMailer
  def approval_needed
    @close = LoanPeriodClose.where(entity_id: @entity.id).find(params[:record_id])
    @income_cents = @close.loan_period_figures.sum("(income_cents + discount_cents) * COALESCE(exchange_rate, 1)")
    @receivable_cents = @close.loan_period_figures.sum(:receivable_fund_cents)
    send_mail(subject: "A loan period is waiting for approval: #{@close.fund.name}")
  end
end
