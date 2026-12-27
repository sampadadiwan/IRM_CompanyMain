# ⑤ One result of a covenant on one test date. A correction adds a row and empties `current` on the old one, so both stay
# on record. A waiver sets waived_until and leaves the breach as it is.
# Worked examples H47–H53, E44, E45, E50, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantTest < ApplicationRecord
  RESULTS = %w[pass warning breach missing untestable].freeze
  # The latest test date of its covenant that counts. Bind :yes to true
  NEWEST = "loan_covenant_tests.test_on = (SELECT MAX(later.test_on) FROM loan_covenant_tests later " \
           "WHERE later.loan_covenant_id = loan_covenant_tests.loan_covenant_id AND later.current = :yes)".freeze

  belongs_to :entity
  belongs_to :loan_covenant
  belongs_to :document, optional: true
  belongs_to :kpi_report, optional: true
  # Empty when CapHive marked it missing
  belongs_to :user, optional: true
  has_many :loan_credit_decisions, dependent: :restrict_with_error, inverse_of: :loan_covenant_test
  attr_readonly :entity_id, :loan_covenant_id, :test_on

  validates :test_on, presence: true
  validates :result, inclusion: { in: RESULTS }
  validates :note, length: { maximum: 500 }
  validate :same_firm

  # The results that count: not the ones a correction replaced
  scope :counting, -> { where(current: true) }
  scope :newest, -> { counting.where(NEWEST, yes: true) }
  # A breach nobody has waived up to that day
  scope :unwaived, ->(on) { where(waived_until: nil).or(where(waived_until: ...on)) }
  # Where a covenant still tested stands: its latest result is a breach, and it isn't waived
  scope :breached, ->(on) { newest.where(result: "breach").merge(unwaived(on)).joins(:loan_covenant).where(loan_covenants: { ended_on: nil }) }

  private

  def same_firm
    errors.add(:base, "The covenant belongs to another firm") if loan_covenant && loan_covenant.entity_id != entity_id
    errors.add(:base, "The document belongs to another firm") if document && document.entity_id != entity_id
    errors.add(:base, "The KPI report belongs to another firm") if kpi_report && kpi_report.entity_id != entity_id
  end
end
