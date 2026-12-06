# frozen_string_literal: true

# MCP tool: one deal's pipeline — each investor's step, amounts and days idle (add-support-assistant-coverage,
# card ④; H7, E9, X7). The deal must be one the user may open (McpRecordLookup); the rows come from
# DealInvestorPolicy's scope.
class ListDealPipelineTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_deal_pipeline"

  def self.call(server_context:, deal_id:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    # X7 — another firm's deal (or one this user may not open) reads as not found
    deal, message = McpRecordLookup.find(server_context[:user], "Deal", deal_id)
    return error(message) unless deal

    rows_of_deal = ->(user) { Pundit.policy_scope(user, DealInvestor).where(deal_id: deal.id) }
    today = Time.zone.today
    list_response(server_context:, model: DealInvestor, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:,
                  base: rows_of_deal, includes: %i[deal deal_activity]) do |row|
      # E9 — idle days against the deal's own threshold, not DealInvestor#stagnant? (which hard-codes 7 days)
      days_idle = (today - (row.last_interaction_date || row.updated_at.to_date)).to_i
      { id: row.id, investor_name: row.investor_name, status: row.status, current_step: row.deal_activity&.title,
        total_amount: row.total_amount.format, primary_amount: row.primary_amount.format,
        last_interaction_date: row.last_interaction_date, days_idle:,
        stagnant: deal.stagnant_days.present? && days_idle > deal.stagnant_days,
        view_link: "/deal_investors/#{row.id}" }
    end
  end
end
