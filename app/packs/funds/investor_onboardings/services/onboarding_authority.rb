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
# The same permission can be given on an investment opportunity, a deal or a secondary sale (OnboardingTarget): the advisor
# then brings in a prospect with an interest in place of a commitment (docs/rm_removal_plan.md, piece B). A permission on
# one record never counts for another, and no other access right stands in for it: being added as a stakeholder's advisor
# ("Add Investor Advisor") gives a right held by the stakeholder's company, without the Onboard bit.
#
# Fund staff are not asked: they keep the wizard's own policy checks (InvestorOnboard "staff" mode).
#
# Worked examples H2, E3, E4, X2, X3 — openspec/changes/advisor-lp-onboarding/design.md#-authority-check
class OnboardingAuthority
  # The records of one kind (OnboardingTarget::Kind) this user may onboard into as an outside advisor. Closed ones are
  # included: whether one still takes interests is asked separately (OnboardingTarget.open?). A record of the user's own
  # company is a staff one, not listed here.
  def self.records_for(user, kind)
    kind.model.where(id: granted_ids(user, kind.candidates)).includes(:entity).order(kind.name_column)
  end

  def self.funds_for(user)
    records_for(user, OnboardingTarget::FUND)
  end

  # May this user onboard into anything at all?
  def self.any?(user)
    advisor?(user) && OnboardingTarget::KINDS.any? { |kind| records_for(user, kind).exists? }
  end

  # The ids among candidates that gave this user Onboard
  def self.granted_ids(user, candidates)
    return [] unless advisor?(user)

    # 1. Grants naming this user with the Onboard bit set (a handful of rows)
    grants = AccessRight.where(owner_type: candidates.model_name.name, user_id: user.id).where_permissions(:onboard).pluck(:owner_id, :entity_id)
    return [] if grants.empty?

    # 2. Only a grant made by the record's OWN company counts: folio-advisor rows carry the LP's entity
    granted_by_owner = grants.to_set
    candidates.where(id: grants.map(&:first)).where.not(entity_id: user.entity_id)
              .pluck(:id, :entity_id).select { |id, entity_id| granted_by_owner.include?([id, entity_id]) }.map(&:first)
  end
  private_class_method :granted_ids

  # May this user onboard into this fund, opportunity, deal or sale as an outside advisor?
  def self.allowed?(user, record)
    kind = record && OnboardingTarget.kind_of(record)
    kind.present? && records_for(user, kind).exists?(id: record.id)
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
