# frozen_string_literal: true

# MCP tool: the portfolio companies that need attention, ranked, with the reasons (PortfolioAttention).
# Surface generated from the `portfolio_review` ontology.
class CompaniesNeedingAttentionTool < ApplicationMcpTool
  ontology "companies_needing_attention"

  # The firm's own reading of its companies, as compare_portfolio_holdings is
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_ids: nil, fund_id: nil, sector: nil, limit: nil)
    result = PortfolioAttention.new(user: server_context[:user], portfolio_company_ids:, fund_id:, sector:, limit:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
