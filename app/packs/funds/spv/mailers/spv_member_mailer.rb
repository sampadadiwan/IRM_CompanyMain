# The email of SpvMemberNotifier: the commitment and the numbered next steps, with a signed-in link to the KYC.
class SpvMemberMailer < ApplicationMailer
  helper EmailStyleHelper
  helper CurrencyHelper
  helper ApplicationHelper

  def notify_spv_member
    @commitment = CapitalCommitment.find(params[:capital_commitment_id])
    @fund = @commitment.fund
    # US SPVs on the US site: nothing can be signed before the declaration is accepted
    @eligibility = SpvEligibility.applies_to?(@fund)
    @kyc = @commitment.investor_kyc
    link = { subdomain: @entity&.safe_sub_domain || true, investor_advisor_id: params[:investor_advisor_id] }
    @url = @kyc ? investor_kyc_url(@kyc, **link) : capital_commitment_url(@commitment, **link)
    send_mail(subject: SpvMemberNotifier.subject(@commitment))
  end
end
