# One exchange with another system: an event delivery, a test message or a pass. Rows are the
# connection's Activity history and are never changed once finished (append-only, design D7).
# Phase 1 only lists them; the lifecycle methods arrive with phase 2.
# openspec/changes/integration-connections — design card ⑤.
class IntegrationSyncRun < ApplicationRecord
  KINDS = %w[event_delivery test_message pass].freeze
  TRIGGERS = %w[event manual schedule].freeze
  STATUSES = %w[queued running succeeded failed skipped].freeze
  TERMINAL = %w[succeeded failed skipped].freeze

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :created_by, class_name: "User", optional: true

  attr_readonly :entity_id, :integration_connection_id

  validates :kind, inclusion: { in: KINDS }
  validates :trigger, inclusion: { in: TRIGGERS }
  validates :status, inclusion: { in: STATUSES }
  validates :error_message, length: { maximum: 255 }

  scope :newest_first, -> { order(id: :desc) }

  def terminal? = status.in?(TERMINAL)

  # "Delivered" for deliveries and tests, "Completed" for passes
  def display_status
    case status
    when "succeeded" then kind == "pass" ? "Completed" : "Delivered"
    else status.capitalize
    end
  end
end
