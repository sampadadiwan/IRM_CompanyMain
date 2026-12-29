# Who may send, see and decide US eligibility answers (us-spv-investor-onboarding, design card ②). Every question is
# the KYC's own (InvestorKycPolicy), so these can never be opened by someone who cannot open the KYC (X3).
class InvestorEligibilityDeclarationPolicy < ApplicationPolicy
  # The KYC's rules. A verified KYC still takes a new declaration, so this asks create? with the update right rather
  # than update?, which refuses once verified. US site only
  def create?
    InvestorKyc.us_tax_id? && kyc_policy.show? && kyc_policy.create?(:investor_kyc_update)
  end

  def new?
    create?
  end

  def show?
    InvestorKyc.us_tax_id? && kyc_policy.show?
  end

  # The words it was given on: whoever sees the declaration
  def wording?
    show?
  end

  # X2 — the fund's KYC approvers only: never the investor, nor CapHive support signed in as an approver (item 17)
  def review?
    show? && kyc_policy.kyc_approver? && !user.curr_role_investor? && user.support_user_id.blank?
  end

  def accept?
    review?
  end

  def reject?
    review?
  end

  # Kept as it was sent: its evidence document is not edited or deleted either (Document asks its owner)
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
