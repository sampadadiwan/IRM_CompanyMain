# ③ Recording and reversing a receipt follow the loan. Worked examples X14–X17 — business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanReceiptPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = scope.where(loan_id: LoanPolicy::Scope.new(user, Loan).resolve.reselect("loans.id"))
  end

  def show? = LoanPolicy.new(user, record.loan).show?
  def create? = LoanPolicy.new(user, record.loan).record?
  # Once, and never a reversal itself. A restructure is undone by an approver, from the Credit tab
  def reverse? = create? && record.live? && !record.non_cash?
end
