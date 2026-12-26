# frozen_string_literal: true

# MCP tool: what the fund itself has borrowed from its lenders, as on the Borrowing view (FundBorrowingFigures).
# Worked example H-MF — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class GetFundBorrowingTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "get_fund_borrowing"

  # Repaid or reversed draws shown, newest first
  PAST = 10

  def self.call(server_context:, fund_id:)
    user = server_context[:user]
    # A fund can borrow before it lends, so only its switch is asked for here, not its loans
    fund, message = McpRecordLookup.find(user, "Fund", fund_id)
    return error(message) unless fund
    return error("#{fund.name} has no loans, and no borrowing is recorded for it") unless LoanPolicy.enabled?(fund)

    facilities = Pundit.policy_scope(user, FundFacility).where(fund_id: fund.id).order(:lender_name, :id).to_a
    link = "/funds/#{fund.id}/fund_facilities"
    return json(fund: fund.name, message: "No borrowing is recorded for #{fund.name}") if facilities.empty?

    figures = FundBorrowingFigures.new(fund, facilities, past: PAST)
    json({ fund: fund.name, limit: loan_money(figures.limit, fund.currency), drawn: loan_money(figures.drawn, fund.currency), available: loan_money(figures.available, fund.currency),
           left_out_no_exchange_rate: figures.missing.presence, facilities: figures.rows.map { |row| facility(row) },
           older_draws_not_shown: (figures.hidden_count if figures.hidden_count.positive?), view_link: link }.compact)
  end

  def self.facility(row)
    line = row.facility
    currency = line.currency
    { lender: line.lender_name, limit: loan_money(line.limit_cents, currency), drawn: loan_money(row.drawn, currency), available: loan_money(row.available, currency),
      rate_pct: line.rate_pct&.to_f, last_day_to_draw: line.ends_on, draws: row.draws.map { |draw| draw(draw, currency) } }.compact
  end

  def self.draw(draw, currency)
    { drawn_on: draw.drawn_on, amount: loan_money(draw.amount_cents, currency), still_owed: loan_money(draw.owed_cents, currency), repay_by: draw.due_on, repaid_on: draw.repaid_on,
      # A reversed draw never happened, so it has no days
      days_borrowed: (draw.days_used if draw.live?), interest_paid: loan_money_if_any(draw.interest_cents, currency),
      reversed: ({ on: draw.reversed_at.to_date, by: draw.reversed_by&.full_name, reason: loan_text(draw.reversal_reason) }.compact unless draw.live?) }.compact
  end
end
