# frozen_string_literal: true

# MCP tool: each fund against its limits, regulatory and its own, as the last compliance run found them (FundLimits).
# Surface generated from the `fund_limit` ontology.
class CheckFundLimitsTool < ApplicationMcpTool
  ontology "check_fund_limits"

  # The Compliance screens' own rule: the firm's staff with Compliance access. Never an investor or an advisor
  def self.accessible_by?(user)
    ComplianceAccess.viewer?(user)
  end

  def self.call(server_context:, fund_ids: nil, only_problems: nil)
    result = FundLimits.new(user: server_context[:user], fund_ids:, only_problems:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
