# frozen_string_literal: true

# MCP tool: an open-ended fund's dealing days in a date window (add-support-assistant-coverage, card ④; E16,
# X12, X13). Rows come from DealingDatePolicy's scope, which lists none to investors and RMs (X13).
class ListDealingDaysTool < ApplicationMcpTool
  extend McpFixedListSupport
  extend McpEvergreenFund

  ontology "list_dealing_days"

  def self.call(server_context:, fund_id:, from_date: nil, to_date: nil, limit: nil)
    user = server_context[:user]
    fund, message = evergreen_fund(user, fund_id)
    return error(message) unless fund

    # E16 — the last 90 days when no dates are given; at most 366
    window = date_window(from_date, to_date)
    return error(window) if window.is_a?(String)

    days = Pundit.policy_scope(user, DealingDate).where(fund_id: fund.id, date: window)
    fixed_list(days.reorder(date: :desc), limit:) do |day|
      { date: day.date, cutoff_at: day.cutoff_at, status: day.status, has_subscriptions: day.has_subscriptions,
        has_redemptions: day.has_redemptions, payment_timing: day.payment_timing, confirmed_at: day.confirmed_at,
        closed_at: day.closed_at }
    end
  end
end
