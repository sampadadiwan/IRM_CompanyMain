# frozen_string_literal: true

# MCP tool: one fund's ledger journals in a date window (add-support-assistant-coverage, card ④; H19, E20). The
# fund must be one the user may open; journals come from FundLedgerJournalPolicy's scope (the firm's own).
# Lines, accounts, preparers and approvers are read once for the page, so a long list stays a few queries.
class ListLedgerJournalsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_ledger_journals"

  def self.call(server_context:, fund_id:, from_date: nil, to_date: nil, status: nil, limit: nil)
    user = server_context[:user]
    fund, message = McpRecordLookup.find(user, "Fund", fund_id)
    return error(message) unless fund
    return error("status must be one of: #{FundLedgerJournal::STATUSES.keys.join(', ')}") if status.present? && FundLedgerJournal::STATUSES.keys.exclude?(status.to_s)

    window = date_window(from_date, to_date)
    return error(window) if window.is_a?(String)

    dated = from_date.present? || to_date.present?
    journals = chosen(Pundit.policy_scope(user, FundLedgerJournal).where(fund_id: fund.id), window, status, dated)
    journals = journals.includes(:approved_by, lines: :account).reorder(journal_date: :desc, id: :desc).limit(capped_limit(limit) + 1).to_a
    limited = journals.size > capped_limit(limit)
    journals = journals.first(capped_limit(limit))

    people = LedgerJournalPeople.new(journals)
    # One read of every line's account type for the page (FundLedgerJournal#imbalance_cents)
    types = journals.flat_map(&:lines).filter_map(&:account).to_h { |account| [account.id, account.account_type] }
    money = ->(cents) { Money.new(cents, fund.currency).format }
    json(rows: journals.map do |journal|
      journal.preload_line_types(types)
      imbalance = journal.imbalance_cents
      # H19, E20 — lines by account, and whether it balances
      { id: journal.id, journal_date: journal.journal_date, kind: journal.kind, description: journal.description,
        status: journal.status, prepared_by: people.prepared_by(journal), approved_by: journal.approved_by&.full_name,
        lines: journal.lines.map { |line| { account: line.account&.name, amount: money.call(line.amount_cents.to_d) } },
        imbalance: money.call(imbalance), balanced: journal.balanced?, sent_back_because: journal.rejection_reason.presence,
        imported: journal.import_ref.present? || journal.import_upload_id.present? }.compact
    end, limited:, dates_covered: covered(window, status, dated))
  end

  # With no dates, a status is of any date, and without one everything not approved yet is added to the last 90 days: a draft from the
  # quarter before was left out without a word (Dec 27, 2026)
  def self.chosen(journals, window, status, dated)
    return journals.where({ journal_date: window, status: status.presence&.to_s }.compact) if dated
    return journals.where(status: status.to_s) if status.present?

    journals.where(journal_date: window).or(journals.where.not(status: "approved"))
  end

  # The dates the list is about, in words, so that a part is never taken for all
  def self.covered(window, status, dated)
    return "any date" if status.present? && !dated

    "#{I18n.l(window.first)} to #{I18n.l(window.last)}#{', and what is not approved of any date' unless dated}"
  end
end
