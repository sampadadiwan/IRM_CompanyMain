# ⑧ The fund's own borrowing follows its loans: the firm's staff who can see the fund see it, staff who can edit the fund
# record it. Investors, advisors and other firms never get in.
class FundFacilityPolicy < ApplicationPolicy
  class Scope < Scope
    # LoanPolicy's own rule: it reads only fund_id, which facilities and draws have too
    def resolve = LoanPolicy::Scope.new(user, scope).resolve
  end

  delegate :index?, :show?, :create?, :update?, :record?, to: :loan_policy

  private

  # A blank loan of the fund: every rule of LoanPolicy is about the fund and the firm
  def loan_policy = @loan_policy ||= LoanPolicy.new(user, Loan.new(fund: record.fund, entity_id: record.entity_id))
end
