# Every 5 minutes (design card ⑤, D6):
# - E19 — queue a delivery again when its entry has been Queued over 10 minutes (lost hand-off, X12);
# - E7 — move connections failing for 24 hours to Sync failing (the sweep is the clock).
# Firms with Integrations switched off are skipped (E12). Due pull passes arrive with the first pull
# connector (M2).
class IntegrationSweepJob < ApplicationJob
  queue_as :low

  def perform
    enabled = enabled_entity_ids
    IntegrationSyncRun.stale_queued.where(entity_id: enabled, kind: "event_delivery").select(:id).find_each do |run|
      IntegrationDeliveryJob.perform_later(run.id)
    end
    IntegrationConnection.where(entity_id: enabled, status: "connected")
                         .where(first_failed_at: ...IntegrationConnection::SYNC_FAILING_AFTER.ago).find_each(&:mark_sync_failing!)
  end

  private

  # Entities with any live connection, filtered to the flag in Ruby (flags are a bit field)
  def enabled_entity_ids
    ids = IntegrationConnection.not_disconnected.distinct.pluck(:entity_id)
    Entity.where(id: ids).select(:id, :permissions).select { |entity| entity.permissions.enable_integrations? }.map(&:id)
  end
end
