# "IO to SPV": preview and confirm (create?), status (show?) and undo (destroy?). Company admins of the
# opportunity's firm who may edit the opportunity and create funds (design ⑦ role table).
# Worked examples X6–X9 — openspec/changes/us-spv-vehicle-and-conversion/design.md#worked-examples
class SpvConversionPolicy < ApplicationPolicy
  include SpvFeature

  class Scope < ApplicationPolicy::Scope
    def resolve
      user.has_cached_role?(:company_admin) ? scope.where(entity_id: user.entity_id) : scope.none
    end
  end

  def show?
    spv_feature? && user.has_cached_role?(:company_admin) && belongs_to_entity?(user, record)
  end

  def create?
    # The cheap checks first: the opportunity page asks this for every firm
    show? && parent_in_users_firms?(record.investment_opportunity) &&
      InvestmentOpportunityPolicy.new(user, record.investment_opportunity).update? &&
      FundPolicy.new(user, Fund.new(entity_id: record.entity_id)).create?
  end

  def requeue?
    create?
  end

  def destroy?
    show? && record.completed? && record.fund.present? && !record.fund.deleted? && FundPolicy.new(user, record.fund).update?
  end
end
