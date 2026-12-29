# The Members eligibility tab of a US SPV (us-spv-investor-onboarding, design card ⑥). Headless: the record is the fund.
# Staff of the fund's firm who can open the fund; never an investor or an advisor acting as one, who pass
# FundPolicy#show? too.
class SpvMemberPolicy < ApplicationPolicy
  def index?
    SpvEligibility.applies_to?(record) && user.present? && belongs_to_entity?(user, record) &&
      !user.curr_role_investor? && !user.investor_advisor? && user.enable_kycs && FundPolicy.new(user, record).show?
  end
end
