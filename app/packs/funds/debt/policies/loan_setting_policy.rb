# ⑤ A fund's loan settings follow its loans: staff who can see the fund see them, staff who can edit it change them.
class LoanSettingPolicy < ApplicationPolicy
  class Scope < Scope
    # LoanPolicy's own rule: it reads only fund_id, which settings have too
    def resolve = LoanPolicy::Scope.new(user, scope).resolve
  end

  delegate :show?, :update?, to: :loan_policy

  private

  # A blank loan of the fund: every rule of LoanPolicy is about the fund
  def loan_policy = @loan_policy ||= LoanPolicy.new(user, Loan.new(fund: record.fund, entity_id: record.entity_id))
end
