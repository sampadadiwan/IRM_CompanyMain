# ⑤ A promise the borrower made: a figure to stay within, a document to send, or something to confirm. LoanCovenantEditor
# checks what is typed; this only keeps a row from belonging to another firm.
# Worked examples H47–H53, E43 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenant < ApplicationRecord
  KINDS = %w[figure document confirmation].freeze
  COMPARES = %w[at_least at_most].freeze
  UNITS = %w[x % amount number].freeze
  FREQUENCIES = %w[monthly quarterly half_yearly yearly once].freeze

  belongs_to :entity
  belongs_to :loan
  belongs_to :user
  has_many :loan_covenant_tests, dependent: :restrict_with_error, inverse_of: :loan_covenant
  attr_readonly :entity_id, :loan_id

  validates :name, presence: true, length: { maximum: 100 }
  validates :plain_words, length: { maximum: 250 }
  validates :kpi_name, length: { maximum: 100 }
  validates :kpi_period, length: { maximum: 12 }
  validates :kind, inclusion: { in: KINDS }
  validates :frequency, inclusion: { in: FREQUENCIES }
  validates :compare, inclusion: { in: COMPARES }, allow_nil: true
  validates :unit, inclusion: { in: UNITS }, allow_nil: true
  validates :cure_days, numericality: { only_integer: true, in: 0..365 }, allow_nil: true
  validate :same_firm

  # Still tested
  scope :running, -> { where(ended_on: nil) }

  def to_s = name

  private

  def same_firm
    errors.add(:base, "The loan belongs to another firm") if loan && loan.entity_id != entity_id
  end
end
