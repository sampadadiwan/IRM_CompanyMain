# ⑥ Loans follow the fund: whoever of the firm's own staff can see the fund sees its loans, and whoever can edit the
# fund changes them. Investors, and advisors switched into a firm, never get in, whatever they may see of the fund.
# Worked examples X14–X17 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      return scope.none if LoanPolicy.outsider?(user)

      # The funds the user can see, by the funds' own rule (a firm-only scope would show staff loans of hidden funds)
      scope.where(fund_id: FundPolicy::Scope.new(user, Fund).resolve.reselect("funds.id"))
    end
  end

  # An investor, or an advisor acting inside someone else's firm (switching changes their entity_id)
  def self.outsider?(user) = user.curr_role_investor? || user.investor_advisor?

  # Both switches, on a closed-ended fund
  def self.enabled?(fund) = fund.present? && fund.evergreen_fund_setting.blank? && fund.feature_enabled?(:enable_loans)

  def index? = LoanPolicy.enabled?(fund) && !LoanPolicy.outsider?(user) && FundPolicy.new(user, fund).show?
  def show? = index? && belongs_to_entity?(user, record)
  def create? = show? && FundPolicy.new(user, fund).update? && !fund.snapshot
  def update? = create?
  # Record a draw (and, from phase 2, a receipt or charge)
  def record? = create?
  # Only a loan with nothing lent
  def destroy? = create? && record.persisted? && record.loan_draws.none?

  private

  def fund = record.fund
end
