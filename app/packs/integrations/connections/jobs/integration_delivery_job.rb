# Delivers one queued Activity entry (an event) through its connector (design card ⑤, D6).
# - start! is a conditional queued → running, so a double enqueue delivers once (E19).
# - Transient failures retry after 1, 2, 5, 10 and 15 minutes (≈ 33 min), or the vendor's
#   Retry-After when longer (E32); then the entry fails "<System> was unavailable" (X16).
# - Refused → Needs reconnecting with one alert (X14); Rejected → our bug, connection unchanged.
class IntegrationDeliveryJob < ApplicationJob
  queue_as :low

  WAITS = [1, 2, 5, 10, 15].map(&:minutes).freeze

  def perform(run_id)
    run = IntegrationSyncRun.find_by(id: run_id)
    return if run.nil? || run.terminal?
    return unless run.start!(job_id)

    connection = run.integration_connection
    return if skipped?(run, connection) || foreign?(run, connection)

    deliver(run, connection)
  rescue StandardError => e
    # Anything unexpected before delivery (a bug, a missing class) still ends the entry; never left Running
    IntegrationJobFailure.record(run, e) if run && !run.reload.terminal?
  end

  private

  # The connection may have changed since the entry was queued
  def skipped?(run, connection)
    reason = if !connection.entity.permissions.enable_integrations? then "Integrations switched off"
             elsif !connection.provider_enabled? then "#{connection.provider_label} not enabled for your firm" # integration-entitlements E1
             elsif connection.paused? then "Paused"
             elsif !connection.deliverable? then "Not connected"
             end
    run.skip!(reason) if reason
    reason.present?
  end

  # slack-firm-owned-app D9 — the last check before the network, for every connector: the entry, its connection
  # and the event's own firm must agree, or nothing is sent (a CapHive bug, never the vendor's: health unchanged)
  def foreign?(run, connection)
    payload_entity = run.payload.is_a?(Hash) ? run.payload["entity_id"] : nil
    firms = [run.entity_id, connection.entity_id, payload_entity].compact.map(&:to_i).uniq
    return false if firms.one?

    run.fail!("Not sent: this event belongs to another firm")
    error = StandardError.new("integration delivery firm mismatch run=#{run.id} firms=#{firms.join(',')}")
    ExceptionNotifier.notify_exception(error, data: { integration_sync_run_id: run.id }) if defined?(ExceptionNotifier)
    true
  end

  def deliver(run, connection)
    label = connection.provider_label
    counts = connection.connector.deliver_run(connection, run)
    record_counts(run, counts) if counts.is_a?(Hash)
    run.succeed!
    connection.record_success!
  rescue IntegrationProvider::Refused => e
    run.fail!("#{label} refused CapHive's access", detail: e.message)
    connection.mark_needs_reconnect!("#{label} refused CapHive's access")
  rescue IntegrationProvider::Rejected => e
    Rails.logger.error("[integrations] rejected run=#{run.id} provider=#{connection.provider} error=#{e.message.truncate(100)}")
    record_counts(run, e.counts.except(:detail)) if e.counts.is_a?(Hash)
    run.fail!(e.plain || "#{label} rejected the message", detail: e.message)
  rescue IntegrationProvider::Transient => e
    retry_or_fail(run, connection, e, label)
  rescue StandardError => e
    IntegrationJobFailure.record(run, e)
  end

  # Connectors that send records (Salesforce) report how many; Activity shows them
  def record_counts(run, counts)
    run.update_columns(written_count: counts[:written].to_i, skipped_count: counts[:skipped].to_i, failed_count: counts[:failed].to_i,
                       error_message: counts[:detail]&.to_s&.truncate(255), updated_at: Time.current)
  end

  def retry_or_fail(run, connection, error, label)
    wait = WAITS[executions - 1]
    if wait
      retry_job(wait: [wait, error.retry_after.to_i.seconds].max)
    else
      run.fail!("#{label} was unavailable", detail: error.message)
      connection.record_failure!("#{label} was unavailable")
    end
  end
end
