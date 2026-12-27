# frozen_string_literal: true

# MCP tool: the firm's financial statements (add-support-assistant-coverage, card ④; E23). Rows come from
# FinancialStatementPolicy's scope, which keeps them to funds the user may open; the locked figures
# (frozen_data) are never selected.
class ListFinancialStatementsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_financial_statements"

  # Every column but the wide JSON ones the lookup never returns
  COLUMNS = -> { FinancialStatement.column_names - %w[frozen_data] }

  def self.call(server_context:, fund_id: nil, limit: nil)
    user = server_context[:user]
    statements = Pundit.policy_scope(user, FinancialStatement).select(*COLUMNS.call)
    if fund_id.present?
      fund, message = McpRecordLookup.find(user, "Fund", fund_id)
      return error(message) unless fund

      statements = statements.where(fund_id: fund.id)
    end
    fixed_list(statements.includes(:fund, :locked_by).reorder(end_date: :desc, id: :desc), limit:) do |statement|
      { id: statement.id, fund: statement.fund&.name, start_date: statement.start_date, end_date: statement.end_date,
        status: statement.status, checks_passed: statement.checks_passed_count, checks_failed: statement.failed_checks.size,
        unmapped_count: statement.unmapped_count, locked_by: statement.locked_by&.full_name, locked_on: statement.locked_at&.to_date,
        changed_since_locked: changed(statement) }.compact
    end
  end

  # What the last comparison of the locked figures with the records found; it is stored, and never run here
  def self.changed(statement)
    return unless statement.locked?
    return "not compared since it was locked" if statement.drift_checked_at.nil?

    lines = statement.drift.size
    "#{lines.zero? ? 'no change found' : "#{lines} #{'account'.pluralize(lines)} changed"}, compared on #{I18n.l(statement.drift_checked_at.to_date)}"
  end
end
