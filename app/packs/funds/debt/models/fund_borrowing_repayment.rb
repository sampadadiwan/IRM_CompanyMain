# ⑧ Money the fund paid its lender: principal, interest, or both. Never edited: a mistake is reversed with a reason.
# Worked example H73 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowingRepayment < ApplicationRecord
  audited associated_with: :fund_borrowing

  belongs_to :entity
  belongs_to :fund_borrowing, inverse_of: :repayments
  belongs_to :user
  belongs_to :reversed_by, class_name: "User", optional: true
  attr_readonly :entity_id, :fund_borrowing_id, :paid_on, :amount_cents, :interest_cents, :client_token

  validates :paid_on, presence: true
  validates :client_token, presence: true, length: { maximum: 36 }
  validates :amount_cents, :interest_cents, numericality: { greater_than_or_equal_to: 0 }
  validates :reversal_reason, length: { maximum: 500 }

  scope :live, -> { where(reversed_at: nil) }

  def live? = reversed_at.nil?

  def to_s = "Repayment of #{FundLedgerFormat.money(amount_cents + interest_cents, fund_borrowing.currency)} on #{I18n.l(paid_on)}"
end
