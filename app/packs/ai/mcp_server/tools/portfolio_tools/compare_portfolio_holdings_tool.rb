# frozen_string_literal: true

# MCP tool: the firm's investments ranked, totalled and explained (PortfolioHoldingComparison).
# Surface generated from the `holding_comparison` ontology.
class ComparePortfolioHoldingsTool < ApplicationMcpTool
  ontology "compare_portfolio_holdings"

  # proforma sets planned deals beside the actual holdings, and has a class of its own
  VIEWS = [*PortfolioHoldingComparison::VIEWS, PortfolioProformaComparison::VIEW].freeze

  # Marks, movements and past values are the firm's own. An investor has list_portfolio_holdings, limited to what its screens show
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, view: nil, by: nil, fund_ids: nil, portfolio_company_ids: nil, sector: nil, status: nil, as_of: nil, from: nil, sort: nil,
                limit: nil, price_older_than_months: nil, what_if_change_percent: nil, what_if_multiple: nil)
    # The enums are advertised, but a client can still send another word: refuse it rather than answer another question
    [[view, VIEWS], [by, PortfolioHoldingComparison::GROUPS], [status, PortfolioHoldingComparison::STATUSES],
     [sort, PortfolioHoldingComparison::SORT_OPTIONS]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    comparison = view == PortfolioProformaComparison::VIEW ? PortfolioProformaComparison : PortfolioHoldingComparison
    result = comparison.new(user: server_context[:user], view:, by:, fund_ids:, portfolio_company_ids:, sector:, status:, as_of:, from:, sort:, limit:,
                            price_older_than_months:, what_if_change_percent:, what_if_multiple:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
