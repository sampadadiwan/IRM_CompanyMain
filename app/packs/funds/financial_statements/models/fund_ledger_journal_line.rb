# ④ One line of a manual journal: one of the fund's statement accounts and an amount in that account's natural sign
# (as the statements show it). The ⑤ Journals recipe sums approved lines per account and date.
class FundLedgerJournalLine < ApplicationRecord
  audited associated_with: :journal

  belongs_to :entity
  belongs_to :fund
  belongs_to :journal, class_name: "FundLedgerJournal", foreign_key: :fund_ledger_journal_id, inverse_of: :lines
  # optional: the journal checks every line's account in one query (FundLedgerJournal#accounts_of_fund) — a
  # per-line presence check would load each account (Prosopite)
  belongs_to :account, class_name: "FinancialStatementAccount", foreign_key: :financial_statement_account_id,
                       inverse_of: :ledger_journal_lines, optional: true
  attr_readonly :entity_id, :fund_id

  validates :financial_statement_account_id, presence: true
  validates :amount_cents, numericality: true

  # Scope always copied from the journal, never from the form
  before_validation do
    self.fund_id = journal&.fund_id
    self.entity_id = journal&.entity_id
  end
end
