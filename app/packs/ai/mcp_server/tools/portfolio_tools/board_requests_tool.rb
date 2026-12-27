# frozen_string_literal: true

# MCP tool: what the boards of all the portfolio companies asked their management for, and how often (PortfolioBoardRequests).
# Surface generated from the `portfolio_review` ontology.
class BoardRequestsTool < ApplicationMcpTool
  ontology "board_requests"

  # Board papers are the firm's own, as in promises_and_results
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_ids: nil, fund_id: nil, sector: nil, meetings: nil)
    result = PortfolioBoardRequests.new(user: server_context[:user], portfolio_company_ids:, fund_id:, sector:, meetings:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
