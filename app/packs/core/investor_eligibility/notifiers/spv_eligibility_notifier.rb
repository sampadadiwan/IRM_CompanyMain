# In-app notices about US SPV eligibility: a declaration to review, evidence running out, a limit near
# (us-spv-investor-onboarding, design "Notifications"). Bell only: no email, WhatsApp or push. record is the recipient,
# as in ComplianceNotifier. Recipients are the firm's own staff, chosen by the caller, never an investor.
class SpvEligibilityNotifier < BaseNotifier
  self.delivery_methods = {}

  required_param :message

  # The notifications list shows the subject, which is otherwise filled in when an email goes out
  def recipient_attributes_for(recipient)
    super.merge(subject: params[:message].truncate(255))
  end

  # H1 — an investor sent answers: tell the KYC approvers who can open the KYC
  def self.declaration_submitted(declaration)
    kyc = declaration.investor_kyc
    path = Rails.application.routes.url_helpers.investor_kyc_path(kyc, anchor: "eligibility_card")
    approvers = kyc.entity.employees.active.includes(:roles).select do |user|
      policy = InvestorKycPolicy.new(user, kyc)
      user.id != declaration.declared_by_id && policy.kyc_approver? && policy.show?
    end
    approvers.each do |user|
      with(record: user, entity_id: kyc.entity_id, message: "#{kyc.full_name} sent an eligibility declaration to review", path:).deliver(user)
    end
  end

  notification_methods do
    def message
      params[:message]
    end

    def custom_notification
      nil
    end

    def url
      params[:path]
    end
  end
end
