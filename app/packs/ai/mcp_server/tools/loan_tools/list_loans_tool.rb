# frozen_string_literal: true

# MCP tool: a fund's loans, or the firm's, with where each stands, from the position stored on each loan.
# Worked examples H-MA, E-MA, E-MC, E-MD, X-MD — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class ListLoansTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "list_loans"

  # What people ask for => its loans. A closed loan is closed, however it got there, so it is never "in default"
  STATUSES = {
    "overdue" => ->(loans) { loans.where("loans.overdue_cents > 0") },
    "in_default" => ->(loans) { loans.current.where(credit_status: "default") },
    "watch" => ->(loans) { loans.current.where(credit_status: "watch") },
    "restructured" => ->(loans) { loans.current.where(credit_status: "restructured") },
    "performing" => ->(loans) { loans.where(status: "active", credit_status: "performing") },
    "waiting_for_approval" => ->(loans) { loans.where(status: "submitted") },
    "draft" => ->(loans) { loans.where(status: "draft") },
    "ready_to_lend" => ->(loans) { loans.where(status: "approved") },
    "active" => ->(loans) { loans.where(status: "active") },
    "closed" => ->(loans) { loans.where(status: "closed") }
  }.freeze

  def self.call(server_context:, fund_id: nil, borrower: nil, status: nil, limit: nil)
    # X-MD
    problem = unknown_value("status", status, STATUSES.keys)
    return error(problem) if problem

    loans, message = asked_loans(server_context[:user], fund_id:, borrower:)
    return error(message) unless loans

    loans = STATUSES.fetch(status.to_s).call(loans) if status.present?
    # H-MA — the longest unpaid first; otherwise as in the Loan book
    order = status.to_s == "overdue" ? %i[oldest_unpaid_on id] : %i[borrower_name id]
    loan_list(:loans, loans.reorder(*order).preload(:fund), limit:, totals: totals(loans)) { |page| rows(page) }
  end

  # Every loan that matches, not only those shown. Per currency, so dollars are never added to rupees
  def self.totals(loans)
    loans.unscope(:order).group(:currency).pluck(:currency, Arel.sql("SUM(loans.outstanding_cents)"), Arel.sql("SUM(loans.overdue_cents)"))
         .map { |currency, outstanding, overdue| { outstanding: loan_money(outstanding, currency), overdue: loan_money(overdue, currency) } }
  end

  def self.rows(page)
    # The terms each loan runs on, or the latest while none is approved: one query for the page
    terms = LoanTermsVersion.where(investment_instrument_id: page.map(&:investment_instrument_id)).order(:version_no).group_by(&:investment_instrument_id)
                            .transform_values { |all| all.find { |version| version.status == "active" } || all.last }
    page.map { |loan| row(loan, terms[loan.investment_instrument_id]) }
  end

  def self.row(loan, terms)
    currency = loan.currency
    { **loan_name(loan), fund: loan.fund.name, status: loan.status_label, credit_status: (loan.credit_label unless loan.status == "closed"),
                         rate: loan_words.loan_rate(terms), matures_on: terms&.maturity_on, loan_amount: loan_money(loan.commitment_cents, currency),
                         outstanding: loan_money(loan.outstanding_cents, currency), overdue: loan_money(loan.overdue_cents, currency),
                         days_late: loan_words.loan_days_late(loan), oldest_unpaid_on: loan.oldest_unpaid_on,
                         next_due_on: loan.next_due_on, next_due: (loan_money(loan.next_due_cents, currency) if loan.next_due_on), view_link: loan_link(loan) }.compact
  end
end
