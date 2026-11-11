# ④ ① Fund-ledger emails (FundLedgerNotifier): what happened, why this person got it and what to do. Dates render
# "Mon dd, yyyy" through EmailDateLocalization (bare l(...) in the views, CLAUDE.md). Investors never receive these.
class FundLedgerMailer < ApplicationMailer
  helper ApplicationHelper

  def notice
    @kind = params[:kind].to_s
    @message = params[:message].to_s
    @actor = User.with_deleted.find_by(id: params[:actor_id]) if params[:actor_id].present?
    # Records scoped to the email's firm (ids only travel in the notification)
    @fund = Fund.where(entity_id: @entity.id).find_by(id: params[:fund_id])
    @journal = FundLedgerJournal.where(entity_id: @entity.id).find_by(id: params[:journal_id]) if params[:journal_id].present?
    send_mail(subject: @message.truncate(150))
  end
end
