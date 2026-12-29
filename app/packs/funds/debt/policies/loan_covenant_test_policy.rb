# ⑤ Covenant results follow the covenant's loan. Worked examples X14–X17 — business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanCovenantTestPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve = scope.where(loan_covenant_id: LoanCovenantPolicy::Scope.new(user, LoanCovenant).resolve.reselect("loan_covenants.id"))
  end

  def show? = LoanCovenantPolicy.new(user, record.loan_covenant).show?
  def create? = LoanCovenantPolicy.new(user, record.loan_covenant).update?
end
