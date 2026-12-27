# ① Who may describe a loan in words: whoever may edit its first terms, while the firm's Loan Setup agent is on. Asked
# before every AI round and every change, so a direct request is refused like a click (X30).
class LoanTermsDraftPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = scope.where(loan_id: Pundit.policy_scope!(user, Loan).select(:id))
  end

  # A finished draft can still be read, to see where a term came from
  def show? = LoanPolicy.new(user, record.loan).show?

  def draft?
    loan = record.loan
    # Only the loan's first terms: a later change starts from terms already agreed
    first = loan.latest_version
    first&.version_no == 1 && first.editable? && LoanPolicy.new(user, loan).update? && LoanSetupAgent.on?(loan.entity)
  end
end
