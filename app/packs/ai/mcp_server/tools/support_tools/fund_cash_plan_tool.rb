# frozen_string_literal: true

# MCP tool: money due in and out by month, the cash last recorded, and how much can still be called (FundCashPlan).
# Surface generated from the `fund_operations` ontology.
class FundCashPlanTool < ApplicationMcpTool
  ontology "fund_cash_plan"

  # The fund's own staff: calls and distributions not approved yet are in it
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, view: nil, fund_id: nil, to_date: nil)
    return error("`#{view}` is not one of: #{FundCashPlan::VIEWS.join(', ')}.") if view.present? && FundCashPlan::VIEWS.exclude?(view)

    result = FundCashPlan.new(user: server_context[:user], view:, fund_id:, to_date:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
