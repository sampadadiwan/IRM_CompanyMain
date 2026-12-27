# frozen_string_literal: true

# MCP tool: KPIs side by side across companies or over time, already ranked and compared (PortfolioKpiComparison).
# Surface generated from the `kpi_comparison` ontology.
class ComparePortfolioKpisTool < ApplicationMcpTool
  ontology "compare_portfolio_kpis"

  def self.call(server_context:, kpis:, portfolio_company_ids: nil, fund_id: nil, periods: nil, compare_with: nil, as_of: nil, period: nil, sort: nil,
                sector: nil, add_up: nil, annualise: false, combine: nil, our_share: false,
                same_companies: false, latest: nil)
    # The enums are advertised, but a client can still send another word: refuse it rather than answer another question
    [[compare_with, PortfolioKpiComparison::COMPARISONS], [sort, PortfolioKpiComparison::SORTS], [period, PortfolioKpiComparison::PERIOD_DAYS.keys],
     [add_up, PortfolioKpiTotals::MODES], [combine, PortfolioKpiCombined::MODES], [latest, PortfolioKpiComparison::LATEST]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    result = PortfolioKpiComparison.new(user: server_context[:user], kpis:, portfolio_company_ids:, fund_id:, periods:, compare_with:, as_of:, period:, sort:,
                                        sector:, add_up:, annualise:, combine:, our_share:, same_companies:, latest:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
