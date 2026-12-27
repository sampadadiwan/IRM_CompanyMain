# ② Who may submit, approve and reject a loan's terms. The record is reached through a loan the user can see.
# Approval needs the Approver role and edit access (X4). Whoever prepared the terms may approve them too (H16); the page
# and the audit trail name both people.
class LoanTermsVersionPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      scope.where(investment_instrument_id: Pundit.policy_scope!(user, Loan).select(:investment_instrument_id))
    end
  end

  # The blank payment list: no data, any staff who work with loans
  def template? = !LoanPolicy.outsider?(user) && user.enable_funds && user.entity.permissions.enable_debt_funds?
  def show? = loan_policy&.show? || false
  def update? = (loan_policy&.update? || false) && record.editable?
  def submit? = update?
  def approve? = (loan_policy&.update? || false) && record.submitted? && user.has_cached_role?(:approver)
  def reject? = approve?
  # Whoever prepared it can take it back before anyone decides
  def withdraw? = (loan_policy&.update? || false) && record.submitted? && preparer?

  # Why Approve is greyed out, or nil
  def approve_refusal
    return if !record.submitted? || approve?
    return "Only users with the Approver role can approve terms" unless user.has_cached_role?(:approver)

    "You need edit access to this fund"
  end

  private

  # The person, or the support person behind a Login-as session
  def preparer? = [user.id, user.support_user_id].compact.map(&:to_i).intersect?(record.preparer_ids)

  def loan_policy
    return @loan_policy if defined?(@loan_policy)

    loan = Pundit.policy_scope!(user, Loan).find_by(investment_instrument_id: record.investment_instrument_id)
    @loan_policy = loan && LoanPolicy.new(user, loan)
  end
end
