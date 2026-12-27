# frozen_string_literal: true

# MCP tool: what was entered in Compliance › Setup for the checks to read, and what is missing (ComplianceSetupList).
class GetComplianceSetupTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "get_compliance_setup"

  def self.call(server_context:, fund_ids: nil)
    result = ComplianceSetupList.new(user: server_context[:user], fund_ids:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
