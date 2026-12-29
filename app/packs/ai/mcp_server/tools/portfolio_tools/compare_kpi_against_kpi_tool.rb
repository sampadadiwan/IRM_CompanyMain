# frozen_string_literal: true

# MCP tool: one KPI against another, a row for each portfolio company, for a scatter chart (PortfolioKpiPairs).
# Surface generated from the `kpi_comparison` ontology.
class CompareKpiAgainstKpiTool < ApplicationMcpTool
  ontology "compare_kpi_against_kpi"

  def self.call(server_context:, x_kpi:, y_kpi:, portfolio_company_ids: nil, fund_id: nil, sector: nil, as_of: nil, period: nil, latest: nil)
    [[period, PortfolioKpiComparison::PERIOD_DAYS.keys], [latest, PortfolioKpiComparison::LATEST]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    result = PortfolioKpiPairs.new(user: server_context[:user], x_kpi:, y_kpi:, latest:, portfolio_company_ids:, fund_id:, sector:, as_of:, period:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
