# frozen_string_literal: true

# MCP tool: an open-ended fund's NAVs in a date window (add-support-assistant-coverage, card ④; H13, E15).
# Rows come from FundNavPolicy's scope (an investor sees approved NAVs only).
class ListFundNavsTool < ApplicationMcpTool
  extend McpFixedListSupport
  extend McpEvergreenFund

  ontology "list_fund_navs"

  def self.call(server_context:, fund_id:, from_date: nil, to_date: nil, unit_type: nil, growth: nil, limit: nil)
    user = server_context[:user]
    fund, message = evergreen_fund(user, fund_id)
    return error(message) unless fund

    # E15, E16 — at most 366 days; the last 90 when no dates are given
    window = date_window(from_date, to_date)
    return error(window) if window.is_a?(String)

    seen = Pundit.policy_scope(user, FundNav).where(fund_id: fund.id)
    # Money other investors put in and took out is the firm's own business: an investor gets the prices without it
    flows = FundNavGrowth.new(fund, seen, window) unless user.curr_role_investor?
    return growth_rows(flows, unit_type) if growth

    navs = seen.where(nav_date: window)
    navs = navs.where(unit_type: unit_type.to_s) if unit_type.present?
    # H13 — newest first; draft NAVs are labelled as such
    fixed_list(navs.reorder(nav_date: :desc, unit_type: :asc), limit:) do |nav|
      { nav_date: nav.nav_date, unit_type: nav.unit_type, status: nav.status,
        nav_per_unit: fund_money(nav.nav_per_unit_cents, fund), units_outstanding: nav.units_outstanding&.to_f,
        nav: fund_money(nav.nav_cents, fund), crystallised: nav.crystallised, **(flows ? flows.since_last(nav) : {}) }
    end
  end

  # Return against new money over the whole window
  def self.growth_rows(flows, unit_type)
    return error("growth is for the fund's own staff.") unless flows

    rows = flows.over_window(unit_type: unit_type.presence)
    rows.any? ? json(rows) : error("Growth needs two approved NAVs of a class in these dates.")
  end
end
