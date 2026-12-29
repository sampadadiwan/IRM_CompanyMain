# frozen_string_literal: true

# MCP tool: one statement's integrity checks and whether it can be locked (add-support-assistant-coverage,
# card ④; H20, X20). The statement must be one the user may open (McpRecordLookup → the fixed
# FinancialStatementPolicy scope and show?); the checks are the ones the refresh job stored.
class GetStatementChecksTool < ApplicationMcpTool
  ontology "get_statement_checks"

  # The fields of a stored check that are returned (each check is a small hash the calculator writes)
  CHECK_FIELDS = %w[key status diff note hint bank statement].freeze

  # The check's name as the Checks panel shows it, then its stored result; the calculator stores amounts in
  # cents, so they are returned as money in the fund's currency
  def self.check_row(check, currency)
    row = { check: FinancialStatementCalculator.check_label(check["key"]) }.merge(check.to_h.slice(*CHECK_FIELDS))
    # The bank check's stored sentence repeats its two balances and gives the difference with its paise cut off
    row.delete("note") if check["key"] == "cash" && check["bank"].present? && check["statement"].present?
    # The sums carry parts of a paisa: cut off, a difference of 12,500.00 was said as 12,499.99 (Dec 27, 2026)
    %w[diff bank statement].each { |field| row[field] = Money.new(row[field].to_d.round, currency).format if row[field].present? }
    row
  end

  def self.call(server_context:, financial_statement_id:)
    statement, message = McpRecordLookup.find(server_context[:user], "FinancialStatement", financial_statement_id)
    return error(message) unless statement

    lockable, reason = statement.lockable_with_reason
    json(fund: statement.fund.name, start_date: statement.start_date, end_date: statement.end_date, status: statement.status,
         # The check's name as the Checks panel shows it, then its stored result
         checks: statement.checks_list.map { |check| check_row(check, statement.fund.currency) },
         lockable:, not_lockable_because: lockable ? nil : reason, **on_no_line(statement))
  end

  # The entries that no rule places, by name: they stop the lock, and the count alone did not say what to look for
  def self.on_no_line(statement)
    return {} if statement.unmapped_count.to_i.zero? || statement.locked?

    found = LedgerEntryPlaces.for_period(statement.fund, FundLedgerSetting.find_by(fund_id: statement.fund_id), statement.start_date).unplaced(from: statement.start_date, to: statement.end_date)
    { entries_on_no_line: found.first(LedgerEntryPlaces::MAX_FOUND).map do |entry|
      { name: entry.name, entry_type: entry.type, amount: Money.new((entry.period.zero? ? entry.year : entry.period).round, statement.fund.currency).format, last_dated: entry.last_on }
    end, entries_on_no_line_cut: LedgerView.cut(LedgerEntryPlaces::MAX_FOUND, found.size) }.compact
  end
end
