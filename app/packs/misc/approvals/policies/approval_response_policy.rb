class ApprovalResponsePolicy < ApprovalBasePolicy
  class Scope < Scope
    def resolve
      if user.entity_type == "Group Company"
        scope.where(entity_id: user.entity.child_ids)
      else
        scope.where(entity_id: user.entity_id).or(
          scope.where(response_entity_id: user.entity_id)
        )
      end
    end
  end

  def index?
    user.enable_approvals
  end

  def show?
    user.enable_approvals &&
      (permissioned_employee? || permissioned_investor?)
  end

  def create?
    permissioned_employee?
  end

  def new?
    create?
  end

  def update?
    (create? || permissioned_investor?) && record.approval.due_date >= Time.zone.today
  end

  def edit?
    update?
  end

  def preview?
    permissioned_employee?
  end

  def destroy?
    false
  end

  def approve?
    permissioned_investor? && (record.approval.due_date >= Time.zone.today)
  end

  # SG2 — may the recipient of an emailed answer link (ApprovalResponsesController#email_response)
  # still answer? The link is signed for this response and the recipient's email, but the email
  # alone used to be enough: a deactivated user, or one whose access to the investor had since been
  # removed, could still answer for the investor. The email goes to the investor's approved
  # contacts (ApprovalResponse#send_notification → Investor#notification_users), so that is the
  # entitlement checked here, plus the user who already answered this response. approve? is not
  # reused: it also needs the investor persona and an access right, which the recipient list never
  # required, so it would refuse people the email was legitimately sent to.
  # Worked example SG2 — docs/security/privilege_login_as_signed_links_fixes.md
  def answer_by_email?
    # SG2-X1 — a deactivated user never answers
    return false unless user.active?
    # The user already recorded on this response
    return true if record.response_user_id == user.id

    # SG2-X2 — still an approved contact of the responding investor
    InvestorAccess.approved.exists?(investor_id: record.investor_id, user_id: user.id)
  end
end
