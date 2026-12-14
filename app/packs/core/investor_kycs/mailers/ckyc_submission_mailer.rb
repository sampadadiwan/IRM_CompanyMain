# Emails for CkycSubmissionNotifier (design ⑨)
class CkycSubmissionMailer < ApplicationMailer
  def status_changed
    @submission = CkycSubmission.find(params[:ckyc_submission_id])
    @investor_kyc = @submission.investor_kyc
    send_mail(subject: @notification&.message || "CKYC #{@submission.label} for #{@investor_kyc.full_name}")
  end
end
