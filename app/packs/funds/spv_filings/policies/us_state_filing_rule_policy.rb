# ③ CapHive's default rules are kept by CapHive support; a firm's own by its company admins. Others read them.
# Worked example X4 — openspec/changes/us-spv-filings/business-rules.md
class UsStateFilingRulePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.usable_by(user.entity_id)
    end
  end

  def index?
    SpvFilingAccess.staff?(user) || (support? && SpvFilingAccess.ready?)
  end

  def create?
    return false unless index?
    return support? if record.default?

    user.has_cached_role?(:company_admin) && belongs_to_entity?(user, record)
  end

  # Record that a lawyer has checked it
  def review?
    create? && record.pending_legal_review?
  end
end
