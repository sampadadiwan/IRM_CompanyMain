# A fund's posted, money-in bank transaction, read through a bank feed (openspec/changes/plaid-bank-feed, design ⑤, D4).
# Written only by the feed's pass (PlaidFeedSync); read by RemittanceReconciliationAgent's feed path, which matches the
# call window of these rows exactly as it matches an uploaded statement's rows.
# - One row per bank transaction per bank login (unique index) — re-reads update in place (E14).
# - Money in only, positive, in the fund's currency; pending and outgoing transactions are never kept (E9, E11, E12).
# - A row the bank later withdraws is deleted when no payment was recorded from it (E21), else kept with
#   withdrawn_at (E22) — never matched again either way.
class BankFeedDeposit < ApplicationRecord
  # The payment reference prefix for a deposit recorded from a bank feed (D7, D8 — the cross-source guard reads it)
  REFERENCE_PREFIX = "PLD-".freeze
  # E26 — a call's window starts this many days before its call date
  WINDOW_DAYS = 7
  # Only what the reconciliation run reads (CLAUDE.md: select needed columns when loading many rows)
  AGENT_COLUMNS = %i[id integration_connection_id transaction_id account_mask date amount_cents description counterparty_name].freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :integration_connection

  attr_readonly :entity_id

  validates :transaction_id, presence: true, length: { maximum: 100 }
  validates :date, :amount_cents, presence: true

  scope :live, -> { where(withdrawn_at: nil) }

  # The payment reference for a transaction id: "PLD-" + 32 hex of its SHA-256 = 36 characters, inside
  # capital_remittance_payments.reference_no's 40 (D7). Deterministic, so a re-run finds the payment (E37).
  def self.reference_for(transaction_id)
    "#{REFERENCE_PREFIX}#{Digest::SHA256.hexdigest(transaction_id.to_s)[0, 32]}"
  end

  def self.feed_reference?(reference_no) = reference_no.to_s.start_with?(REFERENCE_PREFIX)

  # The first day of a call's window: its call date (else the day it was created) minus WINDOW_DAYS (E26)
  def self.window_start(capital_call)
    (capital_call.call_date || capital_call.created_at.to_date) - WINDOW_DAYS.days
  end

  # E26, E27 — every live kept deposit of the call's fund inside its window, oldest first, agent columns only
  def self.window_for(capital_call)
    live.where(fund_id: capital_call.fund_id, date: window_start(capital_call)..)
        .order(:date, :id).select(*AGENT_COLUMNS)
  end

  def reference_no = self.class.reference_for(transaction_id)

  def amount = amount_cents.to_d / 100

  # The deposit hash RemittanceReconciliationAgent scores — the same keys an uploaded statement's row produces
  # (parse_narrations), with the feed reference as the bank's own transaction id (tran_id), so
  # RemittanceDepositPaymentApplier.reference_no_for uses it unchanged (D7).
  # @param label [String] the source shown in the Sheet column, e.g. "Bank feed · Chase ****4521"
  # @param parsed [BankDepositNarrationParser::Result]
  def to_deposit_hash(label, parsed, bank_name)
    {
      "sheet" => label,
      "row" => id,
      "bank" => bank_name,
      "raw_narration" => parsed.raw,
      "name" => parsed.name,
      "account_number" => parsed.account_number,
      "pattern" => parsed.pattern,
      "confidence" => parsed.confidence.to_s,
      "internal" => parsed.internal,
      "notes" => parsed.notes,
      "amount" => amount.to_f,
      "tran_id" => reference_no,
      "value_date" => date.iso8601
    }
  end
end
