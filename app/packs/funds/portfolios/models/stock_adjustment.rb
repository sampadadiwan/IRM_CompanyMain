class StockAdjustment < ApplicationRecord
  include ForInvestor

  belongs_to :entity
  belongs_to :portfolio_company, class_name: "Investor"
  belongs_to :investment_instrument
  belongs_to :user

  validates :adjustment, numericality: true
  validates :category, length: { maximum: 10 }, allow_blank: true
  validates :sub_category, length: { maximum: 100 }, allow_blank: true

  # A loan's units follow the money lent, so they can't be split or combined (X20 — debt-fund-management)
  validate(on: :create) { errors.add(:base, LoanMadeRows::ADJUST_REFUSED) if investment_instrument && LoanMadeRows.used_by_loan?(investment_instrument) }

  after_create_commit :apply_stock_adjustment

  def apply_stock_adjustment
    StockAdjustmentJob.perform_later(id)
  end
end
