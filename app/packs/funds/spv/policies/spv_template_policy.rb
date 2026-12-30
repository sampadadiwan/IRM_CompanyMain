# SPV templates are managed by the firm's company admins only (design ⑦ role table).
class SpvTemplatePolicy < ApplicationPolicy
  include SpvFeature

  class Scope < ApplicationPolicy::Scope
    def resolve
      user.has_cached_role?(:company_admin) ? scope.where(entity_id: user.entity_id) : scope.none
    end
  end

  def index?
    spv_feature? && user.enable_funds && user.has_cached_role?(:company_admin)
  end

  def create?
    index?
  end

  def update?
    # X7 — only the firm's own template
    index? && belongs_to_entity?(user, record)
  end

  # As for an SPV: only the US market has declarations
  def declaration?
    SpvEligibility.enabled_for?(record.entity) && record.market == "us" && update?
  end
end
