# frozen_string_literal: true

# MCP tool: the user's deals (add-support-assistant-coverage, card ④; H6, E8). Surface from the `deal`
# ontology; rows from DealPolicy's scope, so an employee sees only deals they have access to (E8).
class ListDealsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_deals"

  def self.call(server_context:, deal_id: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    # One deal by its id, still only within what the user may see
    one = ->(user) { Pundit.policy_scope(user, Deal).where(id: deal_id) } if deal_id.present?
    today = Time.zone.today
    list_response(server_context:, model: Deal, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:, base: one) do |deal|
      # H6 — named fields only; the target formatted in the deal's currency
      { id: deal.id, name: deal.name, status: deal.status, amount: deal.amount.format, currency: deal.currency,
        start_date: deal.start_date, end_date: deal.end_date,
        days_to_end_date: ((deal.end_date - today).to_i if deal.end_date && deal.status == "Open"), archived: deal.archived, stagnant_days: deal.stagnant_days,
        tags: deal.tags, view_link: "/deals/#{deal.id}" }
    end
  end
end
