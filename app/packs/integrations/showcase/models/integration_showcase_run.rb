# One run of a showcase scenario for a firm: where it is, what earlier steps produced, and each step's
# result for the CapHive and vendor columns (integration-showcase, card ③).
class IntegrationShowcaseRun < ApplicationRecord
  STATUSES = %w[ready running passed failed].freeze

  belongs_to :entity
  belongs_to :started_by, class_name: "User", optional: true

  attr_readonly :entity_id, :scenario_key
  validates :status, inclusion: { in: STATUSES }

  scope :latest_for, ->(entity_id, key) { where(entity_id:, scenario_key: key).order(id: :desc) }

  def finished? = status.in?(%w[passed failed])
  def results = Array(step_results)
end
