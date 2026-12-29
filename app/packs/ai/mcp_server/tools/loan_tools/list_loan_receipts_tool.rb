# frozen_string_literal: true

# MCP tool: money received on loans, and what each receipt settled. A reversed one stays in the list and says so, as on
# the loan's page. Never the borrower's bank details: a receipt has only its reference.
class ListLoanReceiptsTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "list_loan_receipts"

  def self.call(server_context:, fund_id: nil, loan_id: nil, borrower: nil, from_date: nil, to_date: nil, limit: nil)
    dates = loan_dates(from_date, to_date)
    return error(dates) if dates.is_a?(String)

    loans, message = asked_loans(server_context[:user], fund_id:, loan_id:, borrower:)
    return error(message) unless loans

    # The row a reversal adds is told on the receipt it reversed
    receipts = LoanReceipt.where(reversal_of_id: nil, loan_id: loans.unscope(:order).select(:id))
    receipts = receipts.where(received_on: dates.first..dates.last) if dates.any?
    ordered = receipts.order(received_on: :desc, id: :desc).preload(loan: :fund, loan_receipt_matches: :loan_due, reversal: :user)
    loan_list(:receipts, ordered, limit:, totals: totals(receipts)) { |page| page.map { |receipt| row(receipt) } }
  end

  # Money that counts, for every receipt that matches: not reversed, and not what a restructure settled without money
  def self.totals(receipts)
    receipts.live.cash.joins(loan: :fund).group("loans.currency", "funds.currency")
            .pluck("loans.currency", "funds.currency", Arel.sql("SUM(loan_receipts.cash_cents)"), Arel.sql("SUM(loan_receipts.tax_cents)"), Arel.sql("SUM(loan_receipts.cash_cents * loan_receipts.exchange_rate)"),
                   Arel.sql("SUM(CASE WHEN loan_receipts.exchange_rate IS NULL THEN 1 ELSE 0 END)"))
            .map do |currency, own, cash, tax, converted, without_rate|
              # Each receipt at the rate of its own day. A total that leaves one out would be wrong, so there is none
              { cash: loan_money(cash, currency), tax_withheld: loan_money(tax, currency), cash_in_fund_currency: (loan_money(converted, own) if currency != own && without_rate.to_i.zero?) }.compact
            end
  end

  # Another currency's money in the fund's, at the rate recorded on its day
  def self.in_fund_currency(receipt, loan)
    return {} if receipt.exchange_rate.nil? || loan.currency == loan.fund.currency

    { cash_in_fund_currency: loan_money(receipt.cash_cents * receipt.exchange_rate, loan.fund.currency), exchange_rate_that_day: receipt.exchange_rate.to_f }
  end

  def self.row(receipt)
    loan = receipt.loan
    currency = loan.currency
    label, meaning = loan_words.loan_receipt_kind(receipt)
    { receipt_id: receipt.id, **loan_name(loan), received_on: receipt.received_on, kind: kind(receipt, label), what_that_means: meaning,
      cash: loan_money(receipt.cash_cents, currency), **in_fund_currency(receipt, loan), tax_withheld: loan_money_if_any(receipt.tax_cents, currency), reference: loan_text(receipt.reference),
      settled: receipt.loan_receipt_matches.map { |match| settled(match, currency) }.presence,
      repaid_early: (loan_money_if_any(receipt.early_principal_cents, currency) unless receipt.non_cash?), kept_on_account: (loan_money(receipt.on_account_cents, currency) if receipt.on_account_cents.positive?),
      used_from_account: (loan_money(-receipt.on_account_cents, currency) if receipt.on_account_cents.negative?),
      reversed: reversed(receipt), view_link: loan_link(loan) }.compact
  end

  def self.kind(receipt, label) = label || (receipt.kind == "applied" ? "Money on account used" : "Received")

  # Which payment, and which part of it
  def self.settled(match, currency)
    { payment_due_on: match.loan_due.due_on, interest: loan_money_if_any(match.interest_cents, currency), principal: loan_money_if_any(match.principal_cents, currency),
      fee: loan_money_if_any(match.fee_cents, currency) }.compact
  end

  # What it settled is owed again
  def self.reversed(receipt)
    return if receipt.reversed_at.nil?

    { on: receipt.reversed_at.to_date, by: receipt.reversal&.user&.full_name, reason: loan_text(receipt.reversal&.reversal_reason) }.compact
  end
end
