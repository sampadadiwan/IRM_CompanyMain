# frozen_string_literal: true

# MCP tool: dividends and interest a fund received from portfolio companies (CFO review §2, portfolio income).
# Rows are limited to funds the user may open (Fund policy scope) on top of PortfolioCashflowPolicy's own scope,
# because the cashflow scope alone is firm-wide for staff. Totals are computed in SQL over every matching row.
class ListPortfolioCashflowsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_portfolio_cashflows"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_ids: nil, portfolio_company_id: nil, from_date: nil, to_date: nil, tag: nil, limit: nil)
    user = server_context[:user]
    return error("Portfolio income is not available to you.") unless Pundit.policy(user, PortfolioCashflow).index?

    funds = Pundit.policy_scope(user, Fund)
    funds = funds.where(id: Array(fund_ids).compact) if fund_ids.present?
    cashflows = Pundit.policy_scope(user, PortfolioCashflow).where(fund_id: funds.select(:id))
    cashflows = cashflows.where(portfolio_company_id: portfolio_company_id) if portfolio_company_id.present?
    cashflows = cashflows.where(tag: tag.to_s) if tag.present?

    range = payment_range(from_date, to_date)
    return error(range) if range.is_a?(String)

    cashflows = cashflows.where(payment_date: range) if range

    # Totals over everything that matches, not just the rows below
    totals = currency_totals(cashflows)

    cap = capped_limit(limit)
    rows = cashflows.includes(:fund, :portfolio_company, :investment_instrument)
                    .reorder(payment_date: :desc, id: :desc).limit(cap + 1).to_a
    json(rows: rows.first(cap).map { |cf| row(cf) }, limited: rows.size > cap, totals: totals,
         amounts_in: "major units of each row's / total's currency, the fund's own")
  end

  # Summed per fund in SQL, then per currency here: grouping by a sub-select of the fund's currency is refused by MySQL
  # (only_full_group_by), so the whole lookup failed in production and passed on the test database
  def self.currency_totals(cashflows)
    by_fund = cashflows.unscope(:order).group(:fund_id, :tag).sum(:amount_cents)
    currencies = Fund.where(id: by_fund.keys.map(&:first).uniq).pluck(:id, :currency).to_h
    by_fund.group_by { |(fund_id, tag), _| [currencies[fund_id], tag] }
           .map { |(currency, tag), sums| { currency:, tag:, total: (sums.sum { |_, cents| cents.to_d } / 100).to_f } }
  end

  # @return [Range, nil, String] the payment-date range (open-ended allowed), nil for none, or why it is unusable
  def self.payment_range(from_date, to_date)
    return nil if from_date.blank? && to_date.blank?

    from = from_date.present? ? Date.iso8601(from_date.to_s) : nil
    to = to_date.present? ? Date.iso8601(to_date.to_s) : nil
    return "to_date must be on or after from_date" if from && to && to < from

    from..to
  rescue Date::Error
    "from_date and to_date must be dates as YYYY-MM-DD"
  end

  def self.row(cashflow)
    { id: cashflow.id, fund: cashflow.fund&.name, fund_id: cashflow.fund_id,
      portfolio_company: cashflow.portfolio_company&.investor_name, instrument: cashflow.investment_instrument&.name,
      payment_date: cashflow.payment_date, amount: (cashflow.amount_cents.to_d / 100).to_f, currency: cashflow.fund&.currency,
      tag: cashflow.tag, notes: cashflow.notes.presence && cut_text(cashflow.notes, 200) }
  end
end
