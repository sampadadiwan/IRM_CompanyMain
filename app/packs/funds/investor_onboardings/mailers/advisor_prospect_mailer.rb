# The email of AdvisorProspectNotifier: who, how much, which deal or sale, which advisor, and a signed-in link.
# No attachments.
class AdvisorProspectMailer < ApplicationMailer
  helper EmailStyleHelper
  helper CurrencyHelper
  helper ApplicationHelper

  def notify_advisor_prospect
    @record = params[:record_type] == "DealInvestor" ? DealInvestor.find(params[:record_id]) : Interest.find(params[:record_id])
    @target = AdvisorProspectNotifier.target(@record)
    @advisor = User.find(params[:advisor_id])
    # Their own firm: once switched into a client, entity is the client
    @advisor_firm = @advisor.advisor_entity || @advisor.entity
    send_mail(subject: AdvisorProspectNotifier.subject(@record))
  end
end
