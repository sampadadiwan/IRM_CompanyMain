# frozen_string_literal: true

# MCP tool: the KPI reports asked of portfolio companies, with who has sent theirs, when, and what they wrote (PortfolioKpiReports).
# Surface generated from the `kpi_report` ontology.
class ListKpiReportsTool < ApplicationMcpTool
  ontology "list_kpi_reports"

  def self.call(server_context:, portfolio_company_ids: nil, fund_id: nil, scope: nil, query: {}, sort: nil, limit: nil,
                aggregate: nil, aggregate_field: nil, group_by_field: nil)
    if (message = validation_error(query:, sort:, scope:, aggregate:, aggregate_field:, group_by_field:))
      return error(message)
    end

    json PortfolioKpiReports.new(user: server_context[:user]).list(
      portfolio_company_ids:, fund_id:, scope:, query: ransack_query(query, aggregate_field:, group_by_field:), sort:, limit:, aggregate:
    )
  end
end
