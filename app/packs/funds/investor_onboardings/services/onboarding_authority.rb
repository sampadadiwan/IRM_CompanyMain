# The one rule behind "an advisor may onboard LPs into this fund": the fund's company gave that
# person the Onboard permission on that fund (an AccessRight whose `onboard` bit is set, made by the
# fund's own company), and the person is an active investor advisor working outside that company -
# not staff of it.
#
# Asked by every door (OnboardLpsController, InvestorOnboardingsController, ImportUploadPolicy),
# by each import row, and again by InvestorOnboard itself, so a request that skips a door still
# fails at the engine. It reads the live access right, never the user's cached access rights, so
# removing Onboard bites on the very next request.
#
# Fund staff are not asked: they keep the wizard's own policy checks (InvestorOnboard "staff" mode).
#
# Worked examples H2, E3, E4, X2, X3 — openspec/changes/advisor-lp-onboarding/design.md#-authority-check
class OnboardingAuthority
  # The funds this user may onboard into as an outside advisor. Snapshot funds are reporting
  # copies and never qualify; a fund of the user's own company is a staff fund, not listed here.
  def self.funds_for(user)
    return Fund.none unless advisor?(user)

    # 1. Grants naming this user with the Onboard bit set (a handful of rows)
    grants = AccessRight.where(owner_type: "Fund", user_id: user.id).where_permissions(:onboard).pluck(:owner_id, :entity_id)
    return Fund.none if grants.empty?

    # 2. Only a grant made by the fund's OWN company counts: folio-advisor rows carry the LP's entity
    candidates = Fund.where(id: grants.map(&:first), snapshot: false).where.not(entity_id: user.entity_id)
    granted_by_owner = grants.to_set
    ids = candidates.pluck(:id, :entity_id).select { |id, entity_id| granted_by_owner.include?([id, entity_id]) }.map(&:first)
    Fund.where(id: ids).includes(:entity).order(:name)
  end

  # May this user onboard into this fund as an outside advisor?
  def self.allowed?(user, fund)
    return false if fund.nil? || fund.snapshot?

    funds_for(user).exists?(id: fund.id)
  end

  # Is this user staff of the company (its own user, or a group company's user acting for a child)?
  # Staff are never judged by Onboard: the wizard's own policies decide for them.
  def self.staff_of?(user, entity)
    return false if user.nil? || entity.nil?

    user.entity_id == entity.id || (user.entity_type == "Group Company" && user.entity.child_ids.include?(entity.id))
  end

  # An active investor advisor (the role is what makes them an advisor, wherever they are working)
  def self.advisor?(user)
    user.present? && user.active? && user.has_cached_role?(:investor_advisor)
  end
end
