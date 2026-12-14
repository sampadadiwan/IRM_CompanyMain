# frozen_string_literal: true

# MCP tool: a deal's steps, for one pipeline row or the deal's plan (add-support-assistant-coverage, card ④; H8).
# The deal must be one the user may open; the steps come from DealActivityPolicy's scope.
class ListDealStepsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_deal_steps"

  def self.call(server_context:, deal_id:, deal_investor_id: nil, limit: nil)
    user = server_context[:user]
    # X7 — the deal must be one the user may open
    deal, message = McpRecordLookup.find(user, "Deal", deal_id)
    return error(message) unless deal

    steps = Pundit.policy_scope(user, DealActivity).where(deal_id: deal.id, deal_investor_id: deal_investor_id.presence)
    # H8 — in pipeline order
    fixed_list(steps.reorder(:sequence), limit:) do |step|
      { title: step.title, status: step.status, due_date: step.by_date, sequence: step.sequence, days: step.days }
    end
  end
end
