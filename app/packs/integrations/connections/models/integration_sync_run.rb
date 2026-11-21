# One exchange with another system: an event delivery, a test message, a capture or a pass. Rows are
# the connection's Activity history and are never changed once finished (append-only, design D7).
# Lifecycle transitions are conditional updates, so two workers can't both run one entry (D6, E19).
# openspec/changes/integration-connections — design card ⑤. Worked examples H7, E19, X11.
class IntegrationSyncRun < ApplicationRecord
  KINDS = %w[event_delivery test_message pass capture].freeze
  TRIGGERS = %w[event manual schedule inbound].freeze
  STATUSES = %w[queued running succeeded failed skipped].freeze
  TERMINAL = %w[succeeded failed skipped].freeze
  REQUEUE_AFTER = 10.minutes

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :subject, polymorphic: true, optional: true

  attr_readonly :entity_id, :integration_connection_id

  validates :kind, inclusion: { in: KINDS }
  validates :trigger, inclusion: { in: TRIGGERS }
  validates :status, inclusion: { in: STATUSES }
  validates :error_message, length: { maximum: 255 }

  scope :newest_first, -> { order(id: :desc) }
  scope :stale_queued, -> { where(status: "queued").where(queued_at: ...REQUEUE_AFTER.ago) }

  def terminal? = status.in?(TERMINAL)

  # D7 — a finished entry is history: no further changes
  def readonly?
    super || (persisted? && TERMINAL.include?(status_in_database))
  end

  # queued → running, or running already claimed by this same job (its retry). False if another
  # worker has it or it has finished (E19 — a double enqueue delivers once).
  def start!(job_id)
    now = Time.current
    won = self.class.where(id:)
              .where("status = 'queued' OR (status = 'running' AND job_id = ?)", job_id)
              .update_all(["status = 'running', job_id = ?, started_at = COALESCE(started_at, ?), attempts = attempts + 1, updated_at = ?",
                           job_id, now, now]) == 1
    reload
    won
  end

  def succeed!(written: nil)
    finish!("succeeded", written_count: written || written_count)
  end

  # X11 — error_message is plain words for admins; detail is technical and never shown
  def fail!(message, detail: nil)
    finish!("failed", error_message: message.to_s.truncate(255), error_detail: detail&.to_s&.truncate(2000))
  end

  def skip!(message)
    finish!("skipped", error_message: message.to_s.truncate(255))
  end

  # "Delivered" for deliveries and tests, "Completed" for passes, "Saved" for captures
  def display_status
    return status.capitalize unless status == "succeeded"

    { "pass" => "Completed", "capture" => "Saved" }.fetch(kind, "Delivered")
  end

  # What the Event column says
  def display_event
    return "Test message" if kind == "test_message"
    return "Sync" if kind == "pass"
    return "Saved from #{integration_connection.provider_label}" if kind == "capture"

    IntegrationEvents.label(event_name) || event_name.to_s.humanize
  end

  private

  def finish!(status, **attrs)
    now = Time.current
    self.class.where(id:, status: %w[queued running]).update_all(attrs.merge(status:, finished_at: now, updated_at: now)) == 1
  ensure
    reload
  end
end
