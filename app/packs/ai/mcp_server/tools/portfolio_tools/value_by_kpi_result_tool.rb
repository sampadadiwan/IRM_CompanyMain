# frozen_string_literal: true

# MCP tool: how much of the portfolio's value is in companies that are loss making, below budget or not reporting (PortfolioValueByResult).
# Surface generated from the `portfolio_review` ontology.
class ValueByKpiResultTool < ApplicationMcpTool
  ontology "value_by_kpi_result"

  # The firm's own values, as in compare_portfolio_holdings
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, test: nil, portfolio_company_ids: nil, fund_id: nil, sector: nil)
    # The enum is advertised, but a client can still send another word: refuse it rather than answer another question
    return error("`#{test}` is not one of: #{PortfolioValueByResult::TESTS.join(', ')}.") if test.present? && PortfolioValueByResult::TESTS.exclude?(test)

    result = PortfolioValueByResult.new(user: server_context[:user], test:, portfolio_company_ids:, fund_id:, sector:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
