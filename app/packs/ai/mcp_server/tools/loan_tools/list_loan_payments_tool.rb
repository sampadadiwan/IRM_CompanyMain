# frozen_string_literal: true

# MCP tool: the payments borrowers owe, as on the Dues screen: the same rows, views and totals.
# Payments of a loan nothing was lent on are only a plan, so they are left out, as there.
# Worked examples H-MA, E-MD, X-MD — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class ListLoanPaymentsTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "list_loan_payments"

  # The Dues screen's own rules, except "upcoming": what is still to come, however far away
  STATUSES = { "overdue" => LoanDuesController::VIEW_SQL.fetch("overdue"), "paid" => LoanDuesController::VIEW_SQL.fetch("paid"),
               "upcoming" => "loan_dues.state IN ('open', 'part', 'waiting_for_rate') AND loan_dues.due_on >= :on", "all" => LoanDuesController::VIEW_SQL.fetch("all") }.freeze

  def self.call(server_context:, fund_id: nil, loan_id: nil, borrower: nil, status: nil, from_date: nil, to_date: nil, limit: nil)
    problem = unknown_value("status", status, STATUSES.keys)
    dates = loan_dates(from_date, to_date)
    # X-MD
    return error(problem || dates) if problem || dates.is_a?(String)

    loans, message = asked_loans(server_context[:user], fund_id:, loan_id:, borrower:)
    return error(message) unless loans

    status = status.presence || "all"
    dues = payments(loans, status, *dates)
    # What was paid reads newest first, what is owed oldest first
    ordered = dues.order(due_on: status == "paid" ? :desc : :asc, id: :asc).preload(loan: :fund)
    loan_list(:payments, ordered, limit:, status_shown: status, totals: totals(dues)) { |page| page.map { |due| row(due) } }
  end

  def self.payments(loans, status, from, to)
    dues = LoanDue.live.where.not(state: "written_off").joins(:loan).where(loan_id: LoanAttentionList.lent(loans).unscope(:order).select(:id))
    dues = dues.where(loan_dues: { due_on: from..to }) if from || to
    dues.where(LoanDue.sanitize_sql([STATUSES.fetch(status), { on: Time.zone.today }]))
  end

  # Every payment that matches, per currency, as the Dues cards
  def self.totals(dues)
    dues.group("loans.currency").pluck("loans.currency", Arel.sql("SUM(#{LoanAttentionList::OWED})"), Arel.sql("SUM(loan_dues.settled_cents - loan_dues.non_cash_cents)"),
                                       Arel.sql("SUM(#{LoanAttentionList::OWED} - loan_dues.settled_cents)"))
        .map { |currency, due, received, unpaid| { due: loan_money(due, currency), received: loan_money(received, currency), still_owed: loan_money(unpaid, currency) } }
  end

  def self.row(due)
    loan = due.loan
    currency = loan.currency
    state, late = state_of(due)
    { payment_id: due.id, **loan_name(loan), fund: loan.fund.name, due_on: due.due_on, what_for: loan_words.loan_due_for(due), state:, days_late: late,
      total: (loan_money(due.total_cents, currency) unless due.state == "waiting_for_rate"), received: loan_money(due.received_cents, currency),
      still_owed: (loan_money(due.unpaid_cents, currency) unless due.state == "waiting_for_rate"), settled_on: due.settled_on, view_link: loan_link(loan) }.compact
  end

  # As the Dues screen words it. Late counts from the due date, and a payment due today isn't late
  # @return [Array(String, Integer)] the state, and the days late or nil
  def self.state_of(due)
    late = due.state.in?(%w[open part]) && due.unpaid_cents.positive? && due.due_on < Time.zone.today
    return [due.state == "part" ? "Overdue, part paid" : "Overdue", due.days_late] if late

    [due.state_label, (due.days_late if due.settled_on && due.days_late.positive?)]
  end
end
