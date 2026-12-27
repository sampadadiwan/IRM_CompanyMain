# frozen_string_literal: true

# MCP tool: the compliance register — which breaches are open, overdue, accepted or closed.
# Worked examples H23, X17 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ListComplianceItemsTool < ApplicationMcpTool
  extend McpComplianceSupport

  ontology "list_compliance_items"

  STATES = %w[open overdue explained closed].freeze

  def self.call(server_context:, state: nil, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    message = unknown_value("state", state, STATES)
    return error(message) if message

    user = server_context[:user]
    stale = nil
    list_response(server_context:, model: ComplianceRegisterItem, query:, sort: sort || "fix_by asc", limit:, aggregate:, aggregate_field:, group_by_field:, fund_ids:,
                  base: ->(reader) { in_state(compliance_rows(reader, ComplianceRegisterItem), state) },
                  includes: [:fund, :assignee, :first_result, :approved_result, { last_result: :compliance_run, fund_compliance_pack: %i[compliance_pack compliance_pack_version] }]) do |item|
      # One query for every fund this user can see, not one per row
      stale ||= out_of_date(ComplianceAccess.fund_ids(user))
      row(item, out_of_date: stale[item.fund_id])
    end
  end

  # H23 — an accepted breach is not open: it has its own state, as on the register's tabs
  def self.in_state(items, state)
    case state
    when "open" then items.needs_action
    when "overdue" then items.needs_action.where(fix_by: ...Time.zone.today)
    when "explained" then items.open_items.where(status: "explained")
    when "closed" then items.closed_items
    else items
    end
  end

  def self.row(item, out_of_date: nil)
    room = ComplianceRoom.new(item.last_result, item.check)
    { id: item.id, fund: item.fund.name, fund_id: item.fund_id, pack: item.fund_compliance_pack.pack_name, **check_label(item),
      status: item.status, opened_on: item.opened_on, fix_by: (item.fix_by if item.needs_action?),
      days_overdue: ((Time.zone.today - item.fix_by).to_i if item.overdue?), assigned_to: item.assignee&.full_name,
      how_far: room.text, accepted_until: (item.review_on if item.explained?), came_back_because: (item.reopened_text if item.needs_action?),
      closed_on: item.closed_on, closed_because: item.closed_label, result_of: item.last_result&.compliance_run&.run_date,
      out_of_date: (true if out_of_date), view_link: "/compliance/register/#{item.id}" }.compact
  end
end
