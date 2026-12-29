# ② The firm's own staff who work with funds. Rates are shared by all of the firm's floating loans.
class BenchmarkRatePolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = LoanPolicy.outsider?(user) ? scope.none : scope.where(entity_id: user.entity_id)
  end

  def index? = staff?
  # The controller also checks that the user can edit the fund the rate is added from (LoanPolicy#create?)
  def create? = staff? && belongs_to_entity?(user, record)

  private

  def staff? = !LoanPolicy.outsider?(user) && user.enable_funds && user.entity.permissions.enable_debt_funds?
end
