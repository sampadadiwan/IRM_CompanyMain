# Every 5 minutes (design card ⑤, D6):
# - E19 — queue a delivery again when its entry has been Queued over 10 minutes (lost hand-off, X12);
# - E7 — move connections failing for 24 hours to Sync failing (the sweep is the clock).
# - salesforce-connector H1, E1, E2 — start a pass for each pull connection that is due.
# Firms with Integrations switched off are skipped (E12, E8).
class IntegrationSweepJob < ApplicationJob
  queue_as :low

  ABANDONED_AFTER = 2.hours

  def perform
    enabled = enabled_entity_ids
    IntegrationSyncRun.stale_queued.where(entity_id: enabled, kind: "event_delivery").select(:id).find_each do |run|
      IntegrationDeliveryJob.perform_later(run.id)
    end
    IntegrationConnection.where(entity_id: enabled, status: "connected")
                         .where(first_failed_at: ...IntegrationConnection::SYNC_FAILING_AFTER.ago).find_each(&:mark_sync_failing!)
    enqueue_due_passes(enabled)
    fail_abandoned_runs
  end

  private

  # A worker killed mid-run leaves its entry Running; retries keep an entry Running for at most ~33 minutes
  def fail_abandoned_runs
    IntegrationSyncRun.where(status: "running").where(updated_at: ...ABANDONED_AFTER.ago).find_each do |run|
      run.fail!(IntegrationJobFailure::MESSAGE, detail: "no progress for #{ABANDONED_AFTER.inspect}")
    end
  end

  # Due: a pull connector, Connected or Sync failing, last pass older than its interval (or never)
  def enqueue_due_passes(enabled)
    # accounting-connectors — books fed by an uploaded export (Tally) pass only on an upload or Sync now
    pull = IntegrationProviders.registry.select { |_key, klass| (provider = klass.new).pull? && provider.scheduled_passes? }
    return if pull.empty?

    IntegrationConnection.where(entity_id: enabled, status: IntegrationConnection::DELIVERABLE, provider: pull.keys)
                         .select(:id, :provider, :last_pass_started_at).each do |connection|
      interval = pull.fetch(connection.provider).new.pass_interval
      next if connection.last_pass_started_at && connection.last_pass_started_at > interval.ago

      IntegrationPassJob.perform_later(connection.id, "schedule")
    end
  end

  # Entities with any live connection, filtered to the flag in Ruby (flags are a bit field)
  def enabled_entity_ids
    ids = IntegrationConnection.not_disconnected.distinct.pluck(:entity_id)
    Entity.where(id: ids).select(:id, :permissions).select { |entity| entity.permissions.enable_integrations? }.map(&:id)
  end
end
