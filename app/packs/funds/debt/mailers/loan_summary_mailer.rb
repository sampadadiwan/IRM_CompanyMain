# ④ Mail for LoanSummaryNotifier. The list is read again when the email is written, so it shows what is true now and only
# funds the person can still see. Dates read "Mar 31, 2027" (CLAUDE.md). No borrower or amount in the subject.
# Worked example H24 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanSummaryMailer < ApplicationMailer
  def morning
    @run = LoanDailyRun.where(entity_id: @entity.id).find(params[:record_id])
    @sections = visible_funds.map { |fund| [fund, LoanAttentionList.call(fund, user: @user, on: @run.run_on)] }.reject { |_, items| items.empty? }
    count = @sections.sum { |_, items| items.size }
    # Everything was dealt with while the email waited
    return if count.zero?

    send_mail(subject: "Loans: #{count} #{'item'.pluralize(count)} #{count == 1 ? 'needs' : 'need'} attention, #{I18n.l(@run.run_on, format: :email, locale: :en)}")
  end

  private

  def visible_funds
    Fund.where(entity_id: @entity.id, id: params[:fund_ids]).order(:name).select { |fund| LoanPolicy.new(@user, Loan.new(fund:, entity_id: fund.entity_id)).index? }
  end
end
