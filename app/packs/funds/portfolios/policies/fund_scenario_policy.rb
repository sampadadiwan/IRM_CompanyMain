# Scenario Studio is staff-only: investors never see scenarios or their results, whatever access
# rights they hold on the fund. Employees need the fund's access right (read to view, update to
# change, destroy to delete); company admins see every fund of their entity.
class FundScenarioPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      return scope.none if user.curr_role_investor?

      scope.where(entity_id: user.entity_id, fund_id: Pundit.policy_scope!(user, Fund).select(:id))
    end
  end

  def index?
    !user.curr_role_investor?
  end

  def show?
    staff? && permissioned_employee?
  end

  def create?
    staff? && permissioned_employee?(:update)
  end

  def new?
    create?
  end

  def update?
    staff? && permissioned_employee?(:update)
  end

  def edit?
    update?
  end

  def publish?
    update?
  end

  def run?
    update?
  end

  def duplicate?
    create?
  end

  def sensitivity?
    show?
  end

  def compute_sensitivity?
    update?
  end

  def flows?
    show?
  end

  def destroy?
    staff? && permissioned_employee?(:destroy)
  end

  private

  def staff?
    !user.curr_role_investor?
  end
end
