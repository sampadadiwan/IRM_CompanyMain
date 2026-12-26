# ② One amount lent, linked to the holding purchase it made. client_token makes a double click one draw (E4).
class LoanDraw < ApplicationRecord
  audited associated_with: :loan

  belongs_to :entity
  belongs_to :loan
  belongs_to :user
  belongs_to :portfolio_investment, optional: true
  attr_readonly :entity_id, :loan_id

  validates :drawn_on, presence: true
  validates :client_token, presence: true, length: { maximum: 36 }
  validates :amount_cents, numericality: { greater_than: 0, message: "must be more than zero" }
  validates :correction_reason, length: { maximum: 500 }

  # The draw that made this holding purchase, or nil for an ordinary investment
  def self.of_purchase(portfolio_investment)
    find_by(portfolio_investment_id: portfolio_investment.id) if portfolio_investment.persisted?
  end

  # What the loan's History calls it
  def to_s = "Draw of #{FundLedgerFormat.money(amount_cents, loan.currency)} on #{I18n.l(drawn_on)}"
end
