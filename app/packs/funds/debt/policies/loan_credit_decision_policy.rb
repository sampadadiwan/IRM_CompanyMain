# ⑤ Who may ask for, decide, dismiss, take back and undo a credit decision. Only about the person: whether the decision is
# still open is LoanCreditDecider's check, under its lock, so someone a moment too late reads what happened instead of
# Access Denied. A page asks the decision's status as well before it draws a button.
# Whoever asked may approve it too, as with terms (H16). Worked example X35 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditDecisionPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = scope.where(loan_id: LoanPolicy::Scope.new(user, Loan).resolve.reselect("loans.id"))
  end

  delegate :show?, to: :loan_policy
  def create? = loan_policy.record?
  def dismiss? = create?
  # Needs edit access to the fund and the Approver role
  def approve? = create? && user.has_cached_role?(:approver)
  def reject? = approve?
  def undo? = approve? && record.kind.in?(%w[write_off restructure])
  # Only the person who asked
  def withdraw? = create? && record.requested_by_id.present? && record.requested_by_id == user.id

  # Why Approve is not offered, or nil
  def approve_refusal
    return if approve?
    return "Only users with the Approver role can approve this" unless user.has_cached_role?(:approver)

    "You need edit access to this fund"
  end

  private

  def loan_policy = @loan_policy ||= LoanPolicy.new(user, record.loan)
end
