# frozen_string_literal: true

# MCP tool: how each company's price moved against its revenue and EBITDA, and the revenue multiple (PortfolioValueTrading).
# Surface generated from the `portfolio_review` ontology.
class CompareValueWithTradingTool < ApplicationMcpTool
  ontology "compare_value_with_trading"

  # Prices and past values are the firm's own, as in compare_portfolio_holdings
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_ids: nil, fund_id: nil, sector: nil, since: nil)
    result = PortfolioValueTrading.new(user: server_context[:user], portfolio_company_ids:, fund_id:, sector:, since:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
