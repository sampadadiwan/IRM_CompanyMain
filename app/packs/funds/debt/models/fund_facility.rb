# ⑧ A credit line the fund itself can borrow from, such as ₹5.00 cr from a bank, in the lender's currency. Recording it
# changes no loan, fund value, return or ledger entry.
# Worked examples H72, E64, X43 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundFacility < ApplicationRecord
  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  belongs_to :user
  has_many :fund_borrowings, dependent: :restrict_with_error, inverse_of: :fund_facility
  attr_readonly :entity_id, :fund_id

  validates :lender_name, presence: { message: "is missing. Enter who lends to the fund" }, length: { maximum: 100 }
  validates :limit_cents, numericality: { greater_than: 0, message: "must be more than zero" }
  validates :rate_pct, numericality: { in: 0..100, message: "must be from 0 to 100" }, allow_nil: true
  validate :same_firm
  validate :supported_currency
  validate :fits_what_was_drawn, on: :update

  # Shows the Borrowing view (E64). One query, asked the same way everywhere so a request runs it once
  def self.any_for?(fund) = exists?(fund_id: fund.id)

  # What the fund still owes the lender. Always asked of the database: the caller holds the facility's lock
  def drawn_cents = fund_borrowings.outstanding.sum(Arel.sql("fund_borrowings.amount_cents - fund_borrowings.repaid_cents")).to_d

  # The last day to draw has passed
  def ended?(on = Time.zone.today) = ends_on.present? && ends_on < on

  def to_s = "Facility from #{lender_name}"

  # The attributes' names inside messages
  def self.human_attribute_name(attribute, options = {})
    { "limit_cents" => "Limit", "rate_pct" => "Rate", "lender_name" => "Lender" }.fetch(attribute.to_s) { super }
  end

  private

  def same_firm
    errors.add(:base, "The fund belongs to another firm") if fund && fund.entity_id != entity_id
  end

  # Amounts are kept in hundredths, as for loans
  def supported_currency
    errors.add(:base, "Choose a currency") if currency.blank?
    errors.add(:base, "Borrowing in #{currency} isn't supported yet") if currency.present? && !Loan.currency_supported?(currency)
  end

  def fits_what_was_drawn
    # Every draw was typed in the old currency
    errors.add(:base, "The currency can't change after a draw") if currency_changed? && fund_borrowings.exists?
    return unless limit_cents_changed?

    drawn = drawn_cents
    errors.add(:base, "#{FundLedgerFormat.money(drawn, currency)} is drawn, so the limit can't be less") if limit_cents < drawn
  end
end
