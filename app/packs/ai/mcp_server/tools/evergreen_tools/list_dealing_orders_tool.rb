# frozen_string_literal: true

# MCP tool: an open-ended fund's subscription and redemption orders (add-support-assistant-coverage, card ④;
# H14). Rows come from DealingOrderPolicy's scope (FundBasePolicy: an investor sees their own orders); dealt
# units are what earlier dealing days filled (DealingOrder#filled_so_far), so a gated redemption shows as
# part-filled.
class ListDealingOrdersTool < ApplicationMcpTool
  extend McpFixedListSupport
  extend McpEvergreenFund

  ontology "list_dealing_orders"

  def self.call(server_context:, fund_id:, kind: nil, status: nil, investor_id: nil, limit: nil)
    user = server_context[:user]
    fund, message = evergreen_fund(user, fund_id)
    return error(message) unless fund
    # Typed filters only: an unknown value is refused, naming the allowed ones
    return error("kind must be one of: #{DealingOrder::KINDS.join(', ')}") if kind.present? && DealingOrder::KINDS.exclude?(kind.to_s)
    return error("status must be one of: #{DealingOrder::STATUSES.join(', ')}") if status.present? && DealingOrder::STATUSES.exclude?(status.to_s)

    # The investor branch of the scope can join; distinct after dropping its order (MySQL refuses DISTINCT with
    # an ORDER BY on a column it does not select)
    orders = Pundit.policy_scope(user, DealingOrder).unscope(:order).distinct.where(fund_id: fund.id)
    orders = orders.where(kind: kind.to_s) if kind.present?
    orders = orders.where(status: status.to_s) if status.present?
    orders = orders.where(investor_id: investor_id.to_i) if investor_id.present?
    fixed_list(orders.includes(:investor, :dealing_date, :dealing_fills).order(id: :desc), limit:) do |order|
      { investor: order.investor&.investor_name, kind: order.kind, status: order.status, unit_type: order.unit_type,
        requested_units: order.units&.to_f, requested_amount: fund_money(order.amount_cents, fund),
        dealt_units: order.filled_so_far[:units].to_f, dealing_day: order.dealing_date&.date,
        received_at: order.received_at, rejected_reason: order.rejected_reason }
    end
  end
end
