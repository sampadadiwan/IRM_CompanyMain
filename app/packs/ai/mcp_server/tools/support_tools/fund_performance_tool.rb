# frozen_string_literal: true

# MCP tool: how funds are doing for their investors, each investor's own return, and what to check before sending (FundPerformance).
# Surface generated from the `fund_performance` ontology.
class FundPerformanceTool < ApplicationMcpTool
  ontology "fund_performance"

  # The fund's own staff only, as investor_positions: it ranks investors beside each other and gives the fund's carry, which an advisor or a
  # relationship manager is not shown in the ledger
  def self.accessible_by?(user) = !FundRatioPolicy.loan_outsider?(user)

  def self.call(server_context:, view: nil, fund_ids: nil, as_of: nil, investor_id: nil, below_paid_in: nil, same_age: nil)
    return error("`#{view}` is not one of: #{FundPerformance::VIEWS.join(', ')}.") if view.present? && FundPerformance::VIEWS.exclude?(view)

    result = FundPerformance.new(user: server_context[:user], view:, fund_ids:, as_of:, investor_id:, below_paid_in:, same_age:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
