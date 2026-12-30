# The email of NewInterestNotifier: who, how much, which opportunity, and a signed-in link. No attachments.
class NewInterestMailer < ApplicationMailer
  helper EmailStyleHelper
  helper CurrencyHelper
  helper ApplicationHelper

  def notify_new_interest
    @eoi = ExpressionOfInterest.find(params[:expression_of_interest_id])
    @investor_name = @eoi.investor_name.presence || @eoi.investor.investor_name
    send_mail(subject: NewInterestNotifier.subject(@eoi))
  end
end
