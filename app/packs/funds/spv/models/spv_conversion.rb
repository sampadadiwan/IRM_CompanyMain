# One attempt to make an SPV from an investment opportunity (design ⑤, D2). Failed and undone rows are kept.
class SpvConversion < ApplicationRecord
  STATUSES = %w[pending completed failed undone].freeze
  LIVE_STATUSES = %w[pending completed].freeze
  # X16, X17 — said wherever the freeze refuses something
  FROZEN_MESSAGE = "This opportunity has an SPV. Undo the SPV to change expressions of interest.".freeze

  audited

  belongs_to :entity
  belongs_to :investment_opportunity
  # with_deleted: an undone conversion still says which fund it made
  belongs_to :fund, -> { with_deleted }, optional: true, inverse_of: false
  belongs_to :spv_template
  belongs_to :user
  belongs_to :undone_by, class_name: "User", optional: true
  has_many :spv_conversion_lines, dependent: :delete_all
  attr_readonly :entity_id, :investment_opportunity_id

  validates :status, inclusion: { in: STATUSES }
  validates :fund_name, presence: true, length: { maximum: 255 }
  validates :commitment_date, presence: true

  STATUSES.each do |name|
    scope name, -> { where(status: name) }
    define_method(:"#{name}?") { status == name }
  end

  # E16 — pending, or completed with a fund that still exists: a fund deleted by support frees the opportunity
  scope :live, lambda {
    where(status: LIVE_STATUSES).where(fund_id: nil).or(where(status: LIVE_STATUSES, fund_id: Fund.select(:id)))
  }

  # A pending job that has not run for this long can be queued again from the status page
  def stale?
    pending? && updated_at < 15.minutes.ago
  end

  def failed_with!(message)
    update!(status: "failed", active_io_id: nil, fund_id: nil, error_message: message.truncate(500))
  end
end
