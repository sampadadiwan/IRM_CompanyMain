# ⑦ One period of a fund's loans whose figures are fixed: draft → submitted → closed, and back open when an approver agrees
# to reopen the latest one. LoanCloseApprover is the only writer of its status. A reopened close keeps its figures as
# history and frees open_key, so the period can be closed again.
# Worked examples H63–H66, E55, E56, X38–X42 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanPeriodClose < ApplicationRecord
  audited associated_with: :fund

  STATUSES = { "draft" => "Draft", "submitted" => "Waiting for approval", "closed" => "Closed", "reopen_requested" => "Waiting to be reopened",
               "reopened" => "Reopened" }.freeze
  # Dates up to its last day can't be used while a close is in one of these
  LOCKED = %w[closed reopen_requested].freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :fund_ledger_journal, optional: true
  belongs_to :reversal_journal, class_name: "FundLedgerJournal", optional: true
  belongs_to :submitted_by, class_name: "User", optional: true
  belongs_to :closed_by, class_name: "User", optional: true
  belongs_to :reopen_requested_by, class_name: "User", optional: true
  belongs_to :reopened_by, class_name: "User", optional: true
  has_many :loan_period_figures, dependent: :destroy, inverse_of: :loan_period_close
  attr_readonly :entity_id, :fund_id, :period_from, :period_to

  validates :period_from, :period_to, presence: true
  validates :status, inclusion: { in: STATUSES.keys }
  validates :rejection_reason, :reopen_reason, length: { maximum: 500 }
  validate :same_firm

  before_validation { self.open_key = status == "reopened" ? nil : "#{fund_id}-#{period_to}" }

  scope :live, -> { where.not(status: "reopened") }
  scope :locked, -> { where(status: LOCKED) }

  STATUSES.each_key { |name| define_method(:"#{name}?") { status == name } }

  class << self
    # The close that makes a date closed, or nil. Everything up to the latest closed day is closed, also dates before the
    # first period: its figures start from them
    def covering(fund_id, date)
      locked.where(fund_id:, period_to: date..).order(:period_to).first if date
    end

    def latest(fund_id) = locked.where(fund_id:).order(:period_to).last

    # The first day the fund's closes count from, or nil before the first one
    def first_day(fund_id) = locked.where(fund_id:).minimum(:period_from)

    # "Jan–Mar 2027", "Mar 2027" or "Dec 2026–Feb 2027"
    def label(from, to)
      month = ->(date, pattern) { I18n.l(date, format: pattern) }
      return month.call(to, "%b %Y") if from.beginning_of_month == to.beginning_of_month

      "#{month.call(from, from.year == to.year ? '%b' : '%b %Y')}–#{month.call(to, '%b %Y')}"
    end
  end

  def label = self.class.label(period_from, period_to)
  def status_label = STATUSES.fetch(status)
  def locked? = status.in?(LOCKED)
  def to_s = "Period close #{label}"

  private

  def same_firm
    errors.add(:base, "The fund belongs to another firm") if fund && fund.entity_id != entity_id
  end
end
