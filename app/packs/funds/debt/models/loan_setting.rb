# ⑤ One fund's loan settings. A fund without a row uses the defaults, so nothing has to be set up.
# Worked examples H54, E47 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanSetting < ApplicationRecord
  audited associated_with: :fund

  CLOSE_FREQUENCIES = %w[monthly quarterly].freeze
  CLOSE_FREQUENCY_LABELS = { "monthly" => "Every month", "quarterly" => "Every quarter" }.freeze

  belongs_to :entity
  belongs_to :fund
  attr_readonly :entity_id, :fund_id

  validates :fund_id, uniqueness: true
  validates :non_accrual_days, numericality: { only_integer: true, in: 1..365, message: "must be a whole number from 1 to 365" }
  validates :close_frequency, inclusion: { in: CLOSE_FREQUENCIES }
  validate :same_firm

  # The fund's row, or an unsaved one with the defaults
  def self.for(fund) = find_by(fund_id: fund.id) || new(fund:, entity_id: fund.entity_id)

  def to_s = "Loan settings"

  private

  def same_firm
    errors.add(:base, "The fund belongs to another firm") if fund && fund.entity_id != entity_id
  end
end
