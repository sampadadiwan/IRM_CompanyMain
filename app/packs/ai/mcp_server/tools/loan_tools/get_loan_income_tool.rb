# frozen_string_literal: true

# MCP tool: what a loan earned month by month, as on its Income tab (LoanIncomeStatement), or what a fund's loans earned
# together, as in the loan report (LoanReport).
# Worked example H-MC — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class GetLoanIncomeTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "get_loan_income"

  def self.call(server_context:, loan_id: nil, fund_id: nil, from_date: nil, to_date: nil)
    dates = loan_dates(from_date, to_date)
    return error(dates) if dates.is_a?(String)
    return error("Give loan_id for one loan, or fund_id for all loans of a fund") if loan_id.present? == fund_id.present?

    user = server_context[:user]
    record, message = loan_id.present? ? loan_record(user, loan_id) : loan_fund(user, fund_id)
    return error(message) unless record

    json(loan_id.present? ? one_loan(record, *dates) : whole_fund(record, user, *dates))
  end

  def self.one_loan(loan, from, to)
    statement = LoanIncomeStatement.call(loan, from:, to:)
    link = loan_link(loan, "income-tab")
    return { **loan_name(loan), message: "Nothing has been lent on this loan yet, so it has earned nothing", view_link: link } unless statement.lent?

    { **loan_name(loan), from: statement.from, to: statement.total.to, total: flows(statement.total, loan.currency),
                         months: statement.months.map { |month| { month: month.from.strftime("%Y-%m"), so_far: (true if month.so_far), **flows(month, loan.currency) }.compact },
                         principal: principal(statement.principal, loan.currency),
                         # E49 — why a month has less income: interest wasn't counted
                         interest_not_counted: statement.stops.map { |stop| loan_words.loan_stop_note(*stop) }.presence,
                         waiting_for_rate_from: statement.waiting&.period_from, doesnt_add_up: (true unless statement.balanced), view_link: link }.compact
  end

  # opening + earned − received − (added, forgiven, reversed) = closing. Nothing is shown for a part that is zero
  def self.flows(row, currency)
    parts = %i[interest pik fees recovery received added forgiven reversed tax].to_h { |key| [NAMES.fetch(key), loan_money_if_any(row[key], currency)] }
    { earned: loan_money(row.earned, currency), **parts, interest_receivable_at_start: loan_money(row.opening, currency),
      interest_receivable_at_end: loan_money(row.closing, currency), overdue_at_end: loan_money_if_any(row.overdue, currency) }.compact
  end

  NAMES = { interest: :interest, pik: :interest_earned_as_pik, fees: :fees_and_charges, recovery: :recovery_after_write_off, received: :interest_and_fees_received,
            added: :added_to_the_loan, forgiven: :forgiven, reversed: :taken_back_in_default, tax: :tax_withheld }.freeze

  def self.principal(moves, currency)
    { at_start: loan_money(moves.opening, currency), lent: loan_money_if_any(moves.lent, currency), added: loan_money_if_any(moves.added, currency), repaid: loan_money_if_any(moves.repaid, currency),
      forgiven: loan_money_if_any(moves.forgiven, currency), swapped_for_shares: loan_money_if_any(moves.swapped, currency), written_off: loan_money_if_any(moves.written_off, currency),
      at_end: loan_money(moves.closing, currency) }.compact
  end

  # In the fund's currency, at the rates of the last day. The total is of every loan, the rows at most 100
  def self.whole_fund(fund, user, from, to)
    report = LoanReport.new(fund, user:, from:, to:, by: "month")
    rows = report.loans.map { |line| { **loan_name(line.loan), **line_of(line, fund.currency), view_link: loan_link(line.loan, "income-tab") } }
    shown = most_rows(rows)
    { fund: fund.name, from: report.from, to: [report.to, Time.zone.today].min, total: line_of(report.total, fund.currency),
      by_month: report.periods.map { |line| { month: line.label, **line_of(line, fund.currency) } },
      to_explain: most_rows(report.exceptions).map { |note| { **loan_name(note.loan), what: note.what, amount: loan_money(note.amount, fund.currency) }.compact }.presence,
      **cut_note(shown.size, rows.size), loans: shown, view_link: "/funds/#{fund.id}/loan_period_closes" }.compact
  end

  def self.line_of(line, currency)
    { earned: loan_money(line.income, currency), fell_due: loan_money(line.due, currency),
      interest_and_fees_in_that: loan_money(line.due - line.principal_due, currency), principal_in_that: loan_money_if_any(line.principal_due, currency), received_of_that: loan_money(line.received, currency),
      interest_receivable_at_end: loan_money(line.receivable, currency), principal_at_end: loan_money(line.outstanding, currency) }.compact
  end
end
