# frozen_string_literal: true

# MCP tool: late, part, over and shared-reference payments on capital calls, paid with no units, and who was left out (CallPaymentChecks).
# Surface generated from the `fund_operations` ontology.
class CheckCallPaymentsTool < ApplicationMcpTool
  ontology "check_call_payments"

  # The fund's own staff: it names other investors
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, view: nil, fund_id: nil, capital_call_id: nil, investor_name: nil)
    return error("view must be one of: #{CallPaymentChecks::VIEWS.join(', ')}.") unless CallPaymentChecks::VIEWS.include?(view)

    result = CallPaymentChecks.new(user: server_context[:user], view:, fund_id:, capital_call_id:, investor_name:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
