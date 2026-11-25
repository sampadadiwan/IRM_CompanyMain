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

  RETRY_WINDOW = 7.days
  RETRY_ALL_LIMIT = 100

  # integration-usability H1 — a failed event delivery can be sent again unless a later entry for the same event
  # and record already went (or is going) through
  def retryable?
    kind == "event_delivery" && status == "failed" &&
      !self.class.where(integration_connection_id:, event_name:, subject_type:, subject_id:).where("id > ?", id)
           .where.not(status: "failed").exists?
  end

  # A new entry for the same event (entries are history, never reopened); `retry_of` keeps the original's
  # delivery id for connectors that send one (webhook D5), so a receiver still de-duplicates
  # webhook-out-v2 H2 — replay: true marks a replayed event (the webhook sends X-CapHive-Replay)
  def self.retry!(run, user, replay: false)
    payload = (run.payload || {}).merge("retry_of" => run.payload&.dig("retry_of") || run.id)
    payload = payload.merge("replay" => true) if replay
    create!(entity_id: run.entity_id, integration_connection_id: run.integration_connection_id, kind: "event_delivery", trigger: "manual",
            event_name: run.event_name, subject_type: run.subject_type, subject_id: run.subject_id, status: "queued",
            queued_at: Time.current, created_by: user, payload:)
  end

  REPLAY_LIMIT = 500

  # webhook-out-v2 H2, E1 — business events (not tests or Send all) delivered or failed in the range, each event once
  # (its first entry), oldest first, at most 500
  def self.replayable_for(connection, range)
    where(integration_connection_id: connection.id, kind: "event_delivery", status: %w[succeeded failed], created_at: range,
          event_name: IntegrationEvents.keys)
      .order(:id).select(:id, :entity_id, :integration_connection_id, :event_name, :subject_type, :subject_id, :payload, :status)
      .limit(REPLAY_LIMIT * 4).to_a
      .uniq { |run| [run.event_name, run.subject_type, run.subject_id] }
      .first(REPLAY_LIMIT)
  end

  # Failed deliveries of the last 7 days that can be retried, oldest first (at most 100)
  def self.retryable_for(connection)
    where(integration_connection_id: connection.id, kind: "event_delivery", status: "failed", created_at: RETRY_WINDOW.ago..)
      .order(:id).limit(RETRY_ALL_LIMIT).select(&:retryable?)
  end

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
    return trigger == "inbound" ? "Sync (instant)" : "Sync" if kind == "pass"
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
