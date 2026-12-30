# Who may add and see a W-9 / W-8 (us-spv-investor-onboarding, design card ②): the KYC's own rules, as for a
# declaration. X5 — another investor of the same fund cannot open it.
class InvestorTaxFormPolicy < ApplicationPolicy
  def create?
    SpvEligibility.enabled_for?(record.investor_kyc&.entity) && kyc_policy.show? && kyc_policy.create?(:investor_kyc_update)
  end

  def new?
    create?
  end

  def show?
    SpvEligibility.enabled_for?(record.investor_kyc&.entity) && kyc_policy.show?
  end

  # A signed form is kept as signed; a new one replaces it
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
