# frozen_string_literal: true

# MCP tool: the distributions still waiting to be approved, paid or emailed (DistributionReview::WorkList). Reads only.
# Worked examples H1, E1, X2 — docs/modules/ai/jarvis/jarvis_distribution_management_design.md
class ListDistributionWorkTool < ApplicationMcpTool
  ontology "list_distribution_work"

  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, fund_id: nil, waiting_for: nil)
    user = server_context[:user]
    if fund_id.present?
      fund, message = McpRecordLookup.find(user, "Fund", fund_id)
      return error(message) unless fund
    end

    result = DistributionReview::WorkList.new(user, fund_id: fund&.id, waiting_for:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
