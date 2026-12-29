# frozen_string_literal: true

# MCP tool: the payments of one distribution that something is missing for, by name (DistributionReview::PaymentGaps). Reads only.
# Worked examples H2, E2, X1, X2 — docs/modules/ai/jarvis/jarvis_distribution_management_design.md
class ListDistributionPaymentGapsTool < ApplicationMcpTool
  ontology "list_distribution_payment_gaps"

  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, capital_distribution_id:, gap:, limit: nil)
    user = server_context[:user]
    dist, message = McpRecordLookup.find(user, "CapitalDistribution", capital_distribution_id)
    return error(message) unless dist

    result = DistributionReview::PaymentGaps.new(user, dist).call(gap.to_s, limit:)
    result[:error] ? error(result[:error]) : json(result)
  end
end
