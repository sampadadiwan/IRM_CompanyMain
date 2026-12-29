class ImportUploadPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      scope.where(entity_id: user.entity_id).or(scope.where(user_id: user.id))
    end
  end

  def index?
    user.enable_import_uploads
  end

  def show?
    # An outside advisor sees their own onboarding uploads (index/show), nothing else's
    return true if delegated_onboarding_upload? && record.user_id == user.id

    user.enable_import_uploads &&
      (
        owner_policy.permissioned_employee? ||
        owner_allows_import?
      )
  end

  # H7 (OWASP 2026-11): import types whose rows hold Ruby that is evaluated (FundFormula → allocation runs). Only
  # CapHive support may upload them, the same rule as FundFormulaPolicy#create? and the fund formulas page's
  # Upload button (`if current_user.support?`, since 2024-06). User#support? is also true while support is signed
  # in as a client, which is how every such upload in production was made.
  SUPPORT_ONLY_TYPES = %w[FundFormula].freeze

  def create?
    # H7 — checked here, in the request, because the import job cannot tell support from the client it acts as
    return false if SUPPORT_ONLY_TYPES.include?(record.import_type.to_s) && !user.support?
    # An outside advisor with Onboard on the fund (OnboardingAuthority) may START the onboarding sheet, and only that.
    # Never edit, delete or delete the data of an upload (their own or another's): those stay with the fund's staff.
    return true if delegated_onboarding_upload?
    # An employee sheet creates logins and grants roles: only someone who may create users of that firm
    return false if record.import_type.to_s == "Employee" && !may_create_employees?

    upload_allowed?
  end

  # The New User rule (a company admin of the firm), for the firm the upload runs in
  def may_create_employees?
    Pundit.policy(user, User.new(entity_id: record.entity_id)).create?
  end

  # The rule create? had before H7. Editing, deleting and deleting the data of an existing upload keep it, so a
  # firm's own users can still tidy up formula uploads support made for them.
  def upload_allowed?
    user.enable_import_uploads &&
      (
        Pundit.policy(user, record.owner).permissioned_employee? ||
        owner_allows_import?
      )
  end

  # Import types whose owner policy has its own, narrower predicate than the generic import?.
  # Without this an RM refused import_offers? could still upload an offers file to a sale, because
  # only import? (= import_interests? for RMs) was checked (security review 2026-10, H15 follow-up).
  TYPE_PREDICATES = {
    "Offer" => :import_offers?,
    "OfferDocs" => :import_offers?,
    "Interest" => :import_interests?
  }.freeze

  # Non-employee path: the owner's own import rule for this import type, else its generic import?
  def owner_allows_import?
    return false unless owner_policy.respond_to?(:import?)

    predicate = TYPE_PREDICATES[record.import_type.to_s]
    return owner_policy.public_send(predicate) if predicate && owner_policy.respond_to?(predicate)

    owner_policy.import?
  end

  def new?
    create?
  end

  def update?
    upload_allowed?
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end

  def delete_data?
    update?
  end

  # The advisor's door (design.md D9): the onboarding import, owned by a fund they hold Onboard on - no other
  # import type, no other owner. Each sheet row is checked against Onboard again as it is read (InvestorOnboarding).
  # Worked examples H3, X5 — openspec/changes/advisor-lp-onboarding/design.md#-two-doors
  def delegated_onboarding_upload?
    record.import_type.to_s == "InvestorOnboarding" && record.owner.is_a?(Fund) &&
      OnboardingAuthority.allowed?(user, record.owner)
  end

  def owner_policy
    @owner_policy ||= Pundit.policy(user, record.owner)
    @owner_policy
  end
end
