# frozen_string_literal: true

# MCP tool: payments due in by month beside money still to lend and the fund's own repayments, nothing netted (LoanCashPlan).
class LoanCashPlanTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "loan_cash_plan"

  def self.call(server_context:, fund_id: nil, months: nil)
    user = server_context[:user]
    fund, message = LoanLookup.fund_for(self, user, fund_id)
    return error(message) unless fund

    json(LoanCashPlan.new(user, fund).call(months.presence || LoanCashPlan::MONTHS))
  end
end
