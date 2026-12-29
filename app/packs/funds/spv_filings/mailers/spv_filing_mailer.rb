# ⑦ The email of SpvFilingNotifier: the message, the filings it is about and a signed-in link. No attachments.
class SpvFilingMailer < ApplicationMailer
  helper EmailStyleHelper
  helper ApplicationHelper

  def notice
    @message = params[:message]
    @lines = Array(params[:lines])
    @path = params[:path]
    send_mail(subject: "Filings — #{@message.to_s.truncate(150)}")
  end
end
