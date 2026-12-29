# ⑤ Covenants follow the loan (S7). Worked examples X14–X17 — business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanCovenantPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = scope.where(loan_id: LoanPolicy::Scope.new(user, Loan).resolve.reselect("loans.id"))
  end

  def show? = LoanPolicy.new(user, record.loan).show?
  def create? = LoanPolicy.new(user, record.loan).record?
  def update? = create?
  # Stop testing it; its results stay
  def end? = update?
end
