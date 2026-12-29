# frozen_string_literal: true

# MCP tool: one period of a fund's loans — whether it can be closed and what stops it, or how it was closed. The figures
# are worked out now until the period is sent for approval, and the saved ones after that, as on the Period close screen.
# Worked example H-ME — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class GetLoanPeriodCloseTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "get_loan_period_close"

  def self.call(server_context:, fund_id:, period_to: nil)
    dates = loan_dates(period_to, nil)
    return error(dates) if dates.is_a?(String)

    user = server_context[:user]
    fund, message = loan_fund(user, fund_id)
    return error(message) unless fund

    closes = Pundit.policy_scope(user, LoanPeriodClose).where(fund_id: fund.id)
    period, close, problem = find_period(fund, closes, dates.first)
    return error(problem) if problem

    json({ fund: fund.name, period: LoanPeriodClose.label(period.first, period.last), from: period.first, to: period.last,
           **(close && !close.draft? ? saved(close, fund) : prepared(fund, period, close)),
           view_link: "/funds/#{fund.id}/loan_period_closes?period_to=#{period.last.iso8601}" }.compact)
  end

  # The one asked for, or the next to close; when that hasn't begun, the one just closed (LoanPeriodClosesController#load_period)
  # @return [Array] [period, its close or nil, why there is no such period or nil]
  def self.find_period(fund, closes, asked)
    if asked && (close = closes.live.find_by(period_to: asked))
      return [close.period_from..close.period_to, close, nil]
    end

    setting = LoanSetting.for(fund)
    last = LoanPeriodClose.latest(fund.id)
    period = asked ? LoanPeriods.ending(asked, setting:, last:) : LoanPeriods.next(fund, setting:, last:)
    return [nil, nil, "No period to close ends on #{asked.iso8601}. This fund closes #{LoanSetting::CLOSE_FREQUENCY_LABELS[setting.close_frequency].downcase_first}"] if period.nil?

    period = last.period_from..last.period_to if last && period.first > Time.zone.today
    [period, closes.live.find_by(period_to: period.last), nil]
  end

  # Not sent yet: what stops it, what to look at, and the figures as they stand
  def self.prepared(fund, period, close)
    typed = close ? close.loan_period_figures.where(value_typed: true).pluck(:loan_id, :value_cents).to_h : {}
    built = LoanCloseBuilder.call(fund, from: period.first, to: period.last, values: typed)
    { status: "Not sent for approval", can_be_sent: built.ok?, stopped_by: built.blockers.map { |one| problem(one) }, to_look_at: built.warnings.map { |one| problem(one) }.presence,
      sent_back_because: loan_text(close&.rejection_reason), **figures(built.rows.map { |row| LoanPeriodFigure.new(loan: row.loan, **row.attributes) }, fund) }
  end

  def self.problem(one) = { what: one.text, what_to_do: one.action&.dig(:label), view_link: one.action&.dig(:path) }.compact

  # Sent, closed or waiting to be reopened: its saved figures
  def self.saved(close, fund)
    rows = close.loan_period_figures.preload(:loan).sort_by { |figure| [figure.loan.borrower_name, figure.loan_id] }
    { status: close.status_label, waiting_for: WAITING[close.status], sent_by: close.submitted_by&.full_name, closed_by: close.closed_by&.full_name,
      reopening_asked_for_by: (close.reopen_requested_by&.full_name if close.reopen_requested?), reopen_reason: (loan_text(close.reopen_reason) if close.reopen_requested?), **figures(rows, fund) }
  end

  WAITING = { "submitted" => "Someone with the Approver role to approve or send back the close", "reopen_requested" => "Someone with the Approver role to decide on reopening it" }.freeze

  # Each loan in its own currency (E-MA), and what the fund's value counts in the fund's
  def self.figures(rows, fund)
    shown = most_rows(rows)
    { **cut_note(shown.size, rows.size), interest_receivable_in_fund: loan_money(rows.sum(0.to_d, &:receivable_fund_cents), fund.currency), loans: shown.map { |row| figure(row) } }
  end

  def self.figure(row)
    loan = row.loan
    money = ->(cents) { loan_money(cents, loan.currency) }
    { **loan_name(loan), income: money.call(row.income_cents), received: money.call(row.received_cents), interest_receivable: money.call(row.receivable_cents),
                         principal: money.call(row.outstanding_cents), value: money.call(row.value_cents), value_missing: (true if row.value_cents.nil? && row.outstanding_cents.positive?), view_link: loan_link(loan) }.compact
  end
end
