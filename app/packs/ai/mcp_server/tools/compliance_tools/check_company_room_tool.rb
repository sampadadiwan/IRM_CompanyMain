# frozen_string_literal: true

# MCP tool: the room left for each company under a fund's one-company limits, and what one more purchase would do (CompanyLimitRoom).
class CheckCompanyRoomTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "check_company_room"

  def self.call(server_context:, fund_id: nil, company: nil, extra_amount: nil)
    return error("fund_id is needed: find it with list_funds") if fund_id.blank?

    result = CompanyLimitRoom.new(user: server_context[:user], fund_id:, company:, extra_amount:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
