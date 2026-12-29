# ③ The part of a receipt that settles one due, with fee, interest and principal apart: the first two are income, the
# last gives the loan back. Worked examples H18, H21, E22 — business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanReceiptMatch < ApplicationRecord
  belongs_to :entity
  belongs_to :loan_receipt
  belongs_to :loan_due
  attr_readonly :entity_id, :loan_receipt_id, :loan_due_id

  scope :live, -> { joins(:loan_receipt).merge(LoanReceipt.live) }

  def total_cents = fee_cents + interest_cents + principal_cents
end
