# frozen_string_literal: true

# MCP tool: where one figure of an allocation run comes from, and why it differs from the user's own figure,
# another folio or the period before (AllocationReview::FigureTrace). Every amount and difference is worked
# out here, so the model never does arithmetic.
class TraceAllocationFigureTool < ApplicationMcpTool
  extend AllocationRunLookup

  ontology "trace_allocation_figure"

  def self.call(server_context:, name:, allocation_run_id: nil, fund_id: nil, period_end: nil, folio_id: nil, compare_folio_id: nil, user_figure: nil)
    user = server_context[:user]
    run, message = find_run(user, allocation_run_id:, fund_id:, period_end:, name:)
    return error(message) unless run

    json(AllocationReview::FigureTrace.new(user, run, name:, folio_id:, compare_folio_id:, user_figure:).call)
  end
end
