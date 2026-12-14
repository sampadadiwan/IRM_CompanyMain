# frozen_string_literal: true

# MCP tool: a fund's allocation runs (add-support-assistant, new tool 5).
class ListAllocationRunsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_allocation_runs"

  # Runs of the funds the user may allocate (the screen's own rule); see McpRecordLookup.allocation_runs_for
  RUNS_THE_USER_MAY_SEE = ->(user) { McpRecordLookup.allocation_runs_for(user) }

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil,
                group_by_field: nil)
    list_response(server_context:, model: AllocationRun, fund_ids:, query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:, includes: [:fund], base: RUNS_THE_USER_MAY_SEE) do |run|
      { id: run.id, fund: run.fund&.name, start_date: run.start_date, end_date: run.end_date, status: run.status.to_s.truncate(300),
        locked: run.locked, template_name: run.template_name, tag_list: run.tag_list, created_at: run.created_at,
        view_link: "/allocation_runs/#{run.id}" }
    end
  end
end
