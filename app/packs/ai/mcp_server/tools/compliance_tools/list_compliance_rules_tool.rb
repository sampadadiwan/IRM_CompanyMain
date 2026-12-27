# frozen_string_literal: true

# MCP tool: the rules each fund is tested on, where they come from and what the next version changes (ComplianceRuleList).
class ListComplianceRulesTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_rules"

  def self.call(server_context:, fund_ids: nil)
    result = ComplianceRuleList.new(user: server_context[:user], fund_ids:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
