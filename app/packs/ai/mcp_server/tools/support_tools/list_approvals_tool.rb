# frozen_string_literal: true

# MCP tool: approvals and their response counts (add-support-assistant, new tool 9).
class ListApprovalsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_approvals"

  NOT_APPROVER = "You do not hold the approver role, so no approval is waiting for you."

  def self.call(server_context:, awaiting_my_approval: nil, fund_id: nil, approval_id: nil, query: {}, sort: nil, limit: nil,
                aggregate: nil, aggregate_field: nil, group_by_field: nil)
    # Said outright: an empty list would read as "nothing is pending" to someone who can never approve
    return error(NOT_APPROVER) if awaiting_my_approval && !server_context[:user].has_cached_role?(:approver)

    base = ->(user) { approvals(user, awaiting_my_approval:, fund_id:, approval_id:) }
    list_response(server_context:, model: Approval, base:, includes: [:owner], query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:) do |approval|
      { id: approval.id, title: approval.title, due_date: approval.due_date, approved: approval.approved, locked: approval.locked,
        response_status: approval.response_status, owner_type: approval.owner_type, approved_count: approval.approved_count,
        rejected_count: approval.rejected_count, pending_count: approval.pending_count, about: approval.owner&.to_s,
        view_link: "/approvals/#{approval.id}" }
    end
  end

  def self.approvals(user, awaiting_my_approval:, fund_id:, approval_id:)
    scope = Pundit.policy_scope(user, Approval)
    scope = scope.where(id: approval_id.to_i) if approval_id.present?
    scope = scope.where(owner_type: "Fund", owner_id: fund_id.to_i) if fund_id.present?
    return scope unless awaiting_my_approval

    # The Approve button's own rule decides; only open, unapproved ones are checked, so the list stays short
    ids = scope.awaiting_approval.select { |approval| Pundit.policy(user, approval).approve? }.map(&:id)
    scope.where(id: ids)
  end
end
