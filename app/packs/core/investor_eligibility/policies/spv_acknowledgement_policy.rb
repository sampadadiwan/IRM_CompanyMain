# The acknowledgement checkboxes of a US SPV (us-spv-investor-onboarding, design card ⑧). Seen by whoever sees the KYC.
class SpvAcknowledgementPolicy < ApplicationPolicy
  # X17 — only the investor's own side agrees to a statement: never the fund's staff, who would be lifting their own hold,
  # nor CapHive support signed in as the investor
  def create?
    show? && user.curr_role_investor? && user.support_user_id.blank? && kyc_policy.create?(:investor_kyc_update)
  end

  def show?
    SpvEligibility.enabled_for?(record.investor_kyc&.entity) && kyc_policy.show?
  end

  def update?
    false
  end

  def destroy?
    false
  end

  private

  def kyc_policy
    @kyc_policy ||= InvestorKycPolicy.new(user, record.investor_kyc)
  end
end
