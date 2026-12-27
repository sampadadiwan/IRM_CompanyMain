# frozen_string_literal: true

# MCP tool: who approved a capital call or a distribution, and when (FundApprovalHistory).
# Surface generated from the `fund_operations` ontology.
class WhoApprovedTool < ApplicationMcpTool
  ontology "who_approved"

  # The fund's own staff: who approves what is the firm's own business
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, capital_call_id: nil, capital_distribution_id: nil)
    return error("Give capital_call_id or capital_distribution_id.") unless capital_call_id || capital_distribution_id

    type, id = capital_call_id ? ["CapitalCall", capital_call_id] : ["CapitalDistribution", capital_distribution_id]
    # Another firm's record reads as a missing one
    record, message = McpRecordLookup.find(server_context[:user], type, id)
    return error(message) unless record

    json(FundApprovalHistory.new(server_context[:user], record).call)
  end
end
