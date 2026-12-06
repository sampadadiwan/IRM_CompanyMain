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

    journals = Pundit.policy_scope(user, FundLedgerJournal).where(fund_id: fund.id, journal_date: window)
    journals = journals.where(status: status.to_s) if status.present?
    journals = journals.includes(:approved_by, lines: :account).reorder(journal_date: :desc, id: :desc).limit(capped_limit(limit) + 1).to_a
    limited = journals.size > capped_limit(limit)
    journals = journals.first(capped_limit(limit))

    preparers = creators(journals)
    # One read of every line's account type for the page (FundLedgerJournal#imbalance_cents)
    types = journals.flat_map(&:lines).filter_map(&:account).to_h { |account| [account.id, account.account_type] }
    money = ->(cents) { Money.new(cents, fund.currency).format }
    json(rows: journals.map do |journal|
      journal.preload_line_types(types)
      imbalance = journal.imbalance_cents
      # H19, E20 — lines by account, and whether it balances
      { id: journal.id, journal_date: journal.journal_date, kind: journal.kind, description: journal.description,
        status: journal.status, prepared_by: preparers[journal.id], approved_by: journal.approved_by&.full_name,
        lines: journal.lines.map { |line| { account: line.account&.name, amount: money.call(line.amount_cents.to_d) } },
        imbalance: money.call(imbalance), balanced: journal.balanced? }
    end, limited:)
  end

  # The person who created each journal, from the create audits (two queries for the page)
  # @return [Hash{Integer => String}]
  def self.creators(journals)
    return {} if journals.empty?

    creator_ids = {}
    Audited.audit_class.where(auditable_type: "FundLedgerJournal", auditable_id: journals.map(&:id), action: "create")
           .order(:version).pluck(:auditable_id, :user_id).each { |journal_id, user_id| creator_ids[journal_id] ||= user_id }
    names = User.with_deleted.where(id: creator_ids.values.compact.uniq).to_h { |person| [person.id, person.full_name] }
    creator_ids.transform_values { |user_id| names[user_id] }
  end
end
