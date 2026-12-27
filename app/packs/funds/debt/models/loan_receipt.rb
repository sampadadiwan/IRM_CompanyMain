# ③ Money received on a loan, in the loan's currency. Never edited: a mistake is reversed, which adds a second row, so
# both stay in History. The income row and the holding sale it made are remembered, to undo exactly those.
# Worked examples H18, H19, H23, H25, E25–E28 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanReceipt < ApplicationRecord
  audited associated_with: :loan

  # settlement: paid to end a loan in default for less. recovery: arrived after a write-off (H57)
  # forgiven, added, swapped: no money came in; an approved restructure changed what is owed (LoanCreditEffects::Restructure)
  NON_CASH = %w[forgiven added swapped].freeze
  KINDS = (%w[received applied reversal settlement recovery] + NON_CASH).freeze
  EXCESS_USES = { "on_account" => "Keep on account", "early" => "Early repayment" }.freeze

  belongs_to :entity
  belongs_to :loan
  belongs_to :user
  belongs_to :portfolio_cashflow, optional: true
  belongs_to :portfolio_investment, optional: true
  # The draft journal it made in the fund's ledger (H67), and the distribution that paid out its interest (H70)
  belongs_to :fund_ledger_journal, optional: true
  belongs_to :capital_distribution, optional: true
  belongs_to :reversal_of, class_name: "LoanReceipt", optional: true
  belongs_to :loan_credit_decision, optional: true
  has_one :reversal, class_name: "LoanReceipt", foreign_key: :reversal_of_id, inverse_of: :reversal_of, dependent: :restrict_with_error
  has_many :loan_receipt_matches, dependent: :destroy, inverse_of: :loan_receipt
  attr_readonly :entity_id, :loan_id, :received_on, :cash_cents, :tax_cents, :kind

  validates :kind, inclusion: { in: KINDS }
  validates :excess_use, inclusion: { in: EXCESS_USES.keys }, allow_blank: true
  validates :received_on, presence: true
  validates :client_token, presence: true, length: { maximum: 36 }
  validates :reference, length: { maximum: 100 }
  validates :reversal_reason, length: { maximum: 500 }
  validates :cash_cents, :tax_cents, :early_principal_cents, :added_principal_cents, numericality: { greater_than_or_equal_to: 0 }

  # Counts towards what is paid: neither a reversal nor reversed
  scope :live, -> { where(reversal_of_id: nil, reversed_at: nil) }

  scope :cash, -> { where.not(kind: NON_CASH) }
  scope :non_cash, -> { where(kind: NON_CASH) }

  def live? = reversal_of_id.nil? && reversed_at.nil?

  def non_cash? = kind.in?(NON_CASH)

  # Tax the borrower withheld is income too, not a shortfall (H18)
  def gross_cents = cash_cents + tax_cents

  def to_s
    return "Restructure from #{I18n.l(received_on)}" if non_cash?

    "Receipt of #{FundLedgerFormat.money(gross_cents, loan.currency)} on #{I18n.l(received_on)}"
  end
end
