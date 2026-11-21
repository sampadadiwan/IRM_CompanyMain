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
    return if skipped?(run, connection)

    deliver(run, connection)
  end

  private

  # The connection may have changed since the entry was queued
  def skipped?(run, connection)
    reason = if !connection.entity.permissions.enable_integrations? then "Integrations switched off"
             elsif connection.paused? then "Paused"
             elsif !connection.deliverable? then "Not connected"
             end
    run.skip!(reason) if reason
    reason.present?
  end

  def deliver(run, connection)
    label = connection.provider_label
    connection.connector.deliver_event(connection, run.payload)
    run.succeed!
    connection.record_success!
  rescue IntegrationProvider::Refused => e
    run.fail!("#{label} refused CapHive's access", detail: e.message)
    connection.mark_needs_reconnect!("#{label} refused CapHive's access")
  rescue IntegrationProvider::Rejected => e
    Rails.logger.error("[integrations] rejected run=#{run.id} provider=#{connection.provider} error=#{e.message.truncate(100)}")
    run.fail!("#{label} rejected the message", detail: e.message)
  rescue IntegrationProvider::Transient => e
    retry_or_fail(run, connection, e, label)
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
