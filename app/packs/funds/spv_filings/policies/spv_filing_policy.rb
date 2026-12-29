# ⑦ Filings are for the firm's own staff: those who can see the SPV may view, those who can update it may act.
# Worked examples X7, X12 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless SpvFilingAccess.staff?(user)

      # Own firm, and only funds this person may see
      scope.where(entity_id: user.entity_id, fund_id: Pundit.policy_scope!(user, Fund).where(entity_id: user.entity_id).select(:id))
    end
  end

  def index?
    SpvFilingAccess.viewer?(user)
  end

  def show?
    SpvFilingAccess.fund_viewable?(user, record.fund)
  end

  def update?
    SpvFilingAccess.fund_editable?(user, record.fund)
  end

  # Upload proof
  def evidence?
    update? && record.status != "not_required"
  end

  def not_required?
    update? && record.open?
  end

  # E23 — Form D and its amendments only
  def verify?
    update? && record.verifiable? && record.status != "not_required"
  end
end
