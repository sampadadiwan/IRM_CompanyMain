# ⑧ One draw the fund made on a facility. Never edited or deleted: a mistake is reversed with a reason and recorded again.
# repaid_cents, interest_cents and repaid_on have one writer, FundBorrowingRecorder.
# Worked examples H72, H73, H75, E62, E63 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowing < ApplicationRecord
  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  belongs_to :fund_facility, inverse_of: :fund_borrowings
  belongs_to :user
  belongs_to :reversed_by, class_name: "User", optional: true
  has_many :repayments, -> { order(:paid_on, :id) }, class_name: "FundBorrowingRepayment", dependent: :restrict_with_error, inverse_of: :fund_borrowing
  attr_readonly :entity_id, :fund_id, :fund_facility_id, :drawn_on, :due_on, :amount_cents, :client_token

  validates :drawn_on, presence: true
  validates :client_token, presence: true, length: { maximum: 36 }
  validates :amount_cents, numericality: { greater_than: 0, message: "must be more than zero" }
  validates :reversal_reason, length: { maximum: 500 }
  validate :same_fund, on: :create

  # Counts: not reversed
  scope :live, -> { where(reversed_at: nil) }
  # Still owed, in full or in part
  scope :outstanding, -> { live.where(repaid_on: nil) }
  # Nothing left to do: repaid, or reversed
  scope :past, -> { where.not(reversed_at: nil).or(where.not(repaid_on: nil)) }

  delegate :lender_name, :currency, to: :fund_facility

  def live? = reversed_at.nil?

  def owed_cents = live? ? amount_cents - repaid_cents : 0

  # From the day drawn to the day fully repaid, or to `on` while money is owed: 01/03 to 28/03 is 27 days (H73, E62).
  # LoanComplianceRows counts the same way in SQL
  def days_used(on = Time.zone.today) = [((repaid_on || on) - drawn_on).to_i, 0].max

  def to_s = "Borrowing of #{FundLedgerFormat.money(amount_cents, currency)} on #{I18n.l(drawn_on)}"

  private

  def same_fund
    return if fund_facility.nil? || [fund_facility.fund_id, fund_facility.entity_id] == [fund_id, entity_id]

    errors.add(:base, "The facility belongs to another fund")
  end
end
