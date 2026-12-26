# frozen_string_literal: true

# MCP tool: what needs attention on a fund's loans: the Overview's own list, in its order (LoanAttentionList).
# Worked example H-MD — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class ListLoanAttentionTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "list_loan_attention"

  def self.call(server_context:, fund_id:, limit: nil)
    user = server_context[:user]
    fund, message = loan_fund(user, fund_id)
    return error(message) unless fund

    list = LoanAttentionList.new(fund, user, Time.zone.today)
    items = list.call
    shown = items.first(capped_limit(limit))
    json({ fund: fund.name, **cut_note(shown.size, items.size), items: shown.map { |item| row(item) },
           # E19 — late, but inside the days of grace the terms give, so not listed yet
           late_within_grace_days: list.in_grace.map { |loan| loan_name(loan) }.presence, view_link: "/funds/#{fund.id}/loan_overview" }.compact)
  end

  # The badge, wording and link of the row on the Overview
  def self.row(item)
    { what: LoanOverviewHelper::ATTENTION_BADGES.fetch(item.kind).last, **(item.loan ? loan_name(item.loan) : {}), lender: item.borrowing&.lender_name, title: item.title, detail: loan_text(item.detail),
      date: item.date, date_is: LoanOverviewHelper::ATTENTION_DATES.fetch(item.kind), amount: loan_money_if_any(item.amount_cents, item.currency),
      what_to_do: item.action[:label], view_link: item.action[:path] }.compact
  end
end
