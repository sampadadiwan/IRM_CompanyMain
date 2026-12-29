# One fetch ("pass") for a connector that reads from another system (salesforce-connector card ⑤, D5):
# claim the connection (one pass at a time; a claim older than 30 minutes is abandoned), run the
# connector's sync_pass, record its counts. Temporary failures retry after 1, 2, 5, 10 and 15 minutes
# (or the vendor's Retry-After when longer) on the same Activity entry; a refusal never retries.
# Worked examples H1, E3, E4, E7, X1, X2.
class IntegrationPassJob < ApplicationJob
  queue_as :low

  WAITS = [1, 2, 5, 10, 15].map(&:minutes).freeze
  TRIGGERS = %w[schedule manual inbound].freeze # inbound: Instant sync (integration-instant-sync)

  def perform(connection_id, trigger = "schedule", user_id = nil, run_id = nil)
    connection = IntegrationConnection.find_by(id: connection_id)
    return unless connection

    clear_push_pending(connection) if trigger == "inbound"

    run = run_id && connection.integration_sync_runs.find_by(id: run_id)
    return if run&.terminal?

    reason = skip_reason(connection)
    return skipped(connection, run, trigger, user_id, reason) if reason

    # E3 — a pass is already running; E4 — unless its claim is over 30 minutes old
    return skipped(connection, run, trigger, user_id, "Already running") unless connection.claim_pass!

    run ||= new_run(connection, trigger, user_id)
    execute(connection, run)
  end

  private

  # integration-instant-sync D3 — the delayed fetch is running: the next push may schedule another
  def clear_push_pending(connection)
    return unless connection.settings_hash.key?("push_pending_until")

    connection.update_columns(settings: connection.settings_hash.except("push_pending_until"), updated_at: Time.current)
  end

  def skip_reason(connection)
    return "Integrations switched off" unless connection.entity.permissions.enable_integrations? # E8
    return "#{connection.provider_label} not enabled for your firm" unless connection.provider_enabled? # integration-entitlements E2
    return "Paused" if connection.paused?
    return "Not connected" unless connection.deliverable? # E2

    nil
  end

  def skipped(connection, run, trigger, user_id, reason)
    if run
      run.skip!(reason)
    elsif trigger == "manual" || reason == "Already running"
      now = Time.current
      IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "pass",
                                 trigger: TRIGGERS.include?(trigger) ? trigger : "schedule", status: "skipped",
                                 error_message: reason, created_by_id: user_id, queued_at: now, finished_at: now)
    end
  end

  def new_run(connection, trigger, user_id)
    now = Time.current
    IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "pass",
                               trigger: TRIGGERS.include?(trigger) ? trigger : "schedule", status: "running",
                               created_by_id: user_id, queued_at: now, started_at: now)
  end

  def execute(connection, run)
    label = connection.provider_label
    run.update_columns(attempts: run.attempts + 1, updated_at: Time.current)
    counts = connection.connector.sync_pass(connection, run) || {}
    record_counts(run, counts)
    run.succeed!
    connection.record_success!
  rescue IntegrationProvider::Skip => e # salesforce-connector E18
    run.skip!(e.plain || e.message)
  rescue IntegrationProvider::Refused => e # X2
    reason = (e.plain if connection.connector.explains_refusals?) || "#{label} refused CapHive's access"
    run.fail!(reason, detail: e.message)
    connection.mark_needs_reconnect!(reason)
  rescue IntegrationProvider::Transient => e # E7, X1
    retry_or_fail(connection, run, e, label)
  rescue IntegrationProvider::Rejected => e
    record_counts(run, e.counts) if e.counts.is_a?(Hash)
    run.fail!(e.plain || "#{label} rejected the request", detail: e.message)
  rescue StandardError => e
    IntegrationJobFailure.record(run, e)
  ensure
    connection.release_pass!
  end

  def record_counts(run, counts)
    run.update_columns(read_count: counts[:read].to_i, written_count: counts[:written].to_i, skipped_count: counts[:skipped].to_i,
                       failed_count: counts[:failed].to_i, error_message: counts[:detail]&.to_s&.truncate(255), updated_at: Time.current)
  end

  def retry_or_fail(connection, run, error, label)
    wait = WAITS[run.attempts - 1]
    if wait
      connection.release_pass! # the retry claims again (inline adapters run it straight away)
      self.class.set(wait: [wait, error.retry_after.to_i.seconds].max)
          .perform_later(connection.id, run.trigger, run.created_by_id, run.id)
    else
      run.fail!("#{label} was unavailable", detail: error.message)
      connection.record_failure!("#{label} was unavailable")
    end
  end
end
