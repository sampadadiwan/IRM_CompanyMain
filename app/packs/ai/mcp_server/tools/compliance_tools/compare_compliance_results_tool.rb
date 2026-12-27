# frozen_string_literal: true

# MCP tool: what changed in one fund's compliance results between two days (ComplianceChanges).
class CompareComplianceResultsTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "compare_compliance_results"

  def self.call(server_context:, fund_id: nil, from_date: nil, to_date: nil)
    return error("fund_id is needed: find it with list_funds") if fund_id.blank?

    days = date_window(from_date, to_date)
    return error(days) if days.is_a?(String)

    result = ComplianceChanges.new(user: server_context[:user], fund_id:, days:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
