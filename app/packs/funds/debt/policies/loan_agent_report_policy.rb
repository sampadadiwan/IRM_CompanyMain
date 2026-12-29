# ⑨ Who may read what a loan agent proposed: whoever may read the fund's loans, or that loan. An investor, an advisor inside
# the firm, someone without access to the fund and another firm are all refused (X-GD). Asked with policy_class, as other
# agents' reports have rules of their own.
# Worked example X-GD — openspec/changes/debt-fund-management/phase9-agents.md#8-security
class LoanAgentReportPolicy < ApplicationPolicy
  # The loan agents' reports only; show? then asks the fund or the loan
  class Scope < Scope
    def resolve = scope.where(support_agent_id: SupportAgent.where(agent_type: LoanAgentService::TYPES).select(:id), owner_type: %w[Fund Loan])
  end

  def show? = loan.present? && LoanPolicy.new(user, loan).show?
  # Take a proposal to its form, or cancel the run
  def use? = loan.present? && LoanPolicy.new(user, loan).record?

  private

  # The loan, or a blank one of the fund. nil when it isn't a loan agent's, or the record is gone
  def loan
    return @loan if defined?(@loan)

    agent = record.support_agent
    owner = record.owner
    @loan = if owner.nil? || !agent.agent_type.in?(LoanAgentService::TYPES) || agent.entity_id != owner.entity_id then nil
            else owner.is_a?(Fund) ? Loan.new(fund: owner, entity_id: owner.entity_id) : owner
            end
  end
end
