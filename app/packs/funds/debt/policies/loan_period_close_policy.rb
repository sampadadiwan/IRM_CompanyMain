# ⑦ Who may see, prepare, approve and reopen a period close. Only about the person: whether the step is still possible is
# LoanCloseApprover's check, under its lock. Whoever submitted a close may approve it too, with the Approver role (A1).
# Worked example X39 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanPeriodClosePolicy < ApplicationPolicy
  class Scope < Scope
    # LoanPolicy's own rule: it reads only fund_id, which closes have too
    def resolve = LoanPolicy::Scope.new(user, scope).resolve
  end

  delegate :index?, :show?, to: :loan_policy
  def prepare? = loan_policy.record?
  # Needs edit access to the fund and the Approver role
  def approve? = prepare? && user.has_cached_role?(:approver)
  # Asking to reopen; an approver then agrees or not
  def reopen? = prepare?

  # Why Approve is not offered, or nil
  def approve_refusal
    return if approve?
    return "Only users with the Approver role can approve this" unless user.has_cached_role?(:approver)

    "You need edit access to this fund"
  end

  private

  # A blank loan of the fund: every rule of LoanPolicy is about the fund
  def loan_policy = @loan_policy ||= LoanPolicy.new(user, Loan.new(fund: record.fund, entity_id: record.entity_id))
end
