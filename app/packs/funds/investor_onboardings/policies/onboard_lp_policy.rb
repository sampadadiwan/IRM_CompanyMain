# The Onboard LPs page: for an outside advisor holding Onboard on at least one fund, opportunity, deal or secondary sale. Fund staff do not use it
# (they open the wizard from their own menu). Worked examples H2, E2 — design.md#-entry
class OnboardLpPolicy < ApplicationPolicy
  # The funds listed: exactly the ones the user holds Onboard on (OnboardingAuthority), nothing broader
  class Scope < BaseScope
    def resolve
      OnboardingAuthority.funds_for(user)
    end
  end

  def index?
    # Any advisor may open it; one with no grant sees the empty state
    OnboardingAuthority.advisor?(user)
  end
end
