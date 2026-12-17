# frozen_string_literal: true

# MCP tool: who would get what in a capital distribution not yet made, by CapitalDistribution#share_for (the one share
# rule the distribution job uses too), saving nothing (DistributionReview::Preview). D-G2.
# Worked examples H12, E40, E41, X6, X7 — docs/modules/ai/support_assistant_plans/distributions.md
class PreviewCapitalDistributionTool < ApplicationMcpTool
  ontology "preview_capital_distribution"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_id:, income: nil, face_value_for_redemption: nil, reinvestment: nil, distribution_on: nil,
                distribution_date: nil)
    user = server_context[:user]
    # X7 — another firm's fund reads as missing; X6 (may not create a distribution here) is refused inside Preview
    fund = Pundit.policy_scope(user, Fund).find_by(id: fund_id.to_i)
    return error("Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}") unless fund

    result = DistributionReview::Preview.new(user, fund, income:, face_value_for_redemption:, reinvestment:, distribution_on:,
                                                         distribution_date:).call
    result[:error] ? error(result[:error]) : json(result)
  rescue Date::Error
    error("distribution_date must be a date as YYYY-MM-DD")
  end
end
