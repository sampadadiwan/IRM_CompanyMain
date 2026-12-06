# frozen_string_literal: true

# MCP tool: approvals and their response counts (add-support-assistant, new tool 9).
class ListApprovalsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_approvals"

  def self.call(server_context:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    list_response(server_context:, model: Approval, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |approval|
      { id: approval.id, title: approval.title, due_date: approval.due_date, approved: approval.approved, locked: approval.locked,
        response_status: approval.response_status, owner_type: approval.owner_type, approved_count: approval.approved_count,
        rejected_count: approval.rejected_count, pending_count: approval.pending_count, view_link: "/approvals/#{approval.id}" }
    end
  end
end
