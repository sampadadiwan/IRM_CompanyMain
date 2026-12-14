# Publishes one committed event to every subscribed connection of the record's firm
# (integration-connections card ④, D6). One query for the connections; the payload is built once.
# - E12 — firms with Integrations off: nothing. E26 — no subscribers: nothing written.
# - E27 — Paused: a Skipped "Paused" entry. E28 — Needs reconnecting / Disconnected: nothing.
# - X12 — the Queued entry is written first; if the queue is down it stays Queued for the sweep.
# - X13 — only the record's own firm's connections.
module IntegrationEventPublisher
  STATUSES = %w[connected sync_failing paused].freeze

  module_function

  def publish(key, record)
    entity = Entity.find(record.entity_id)
    return unless entity.permissions.enable_integrations?

    subscribers = IntegrationConnection.where(entity_id: entity.id, status: STATUSES).to_a.select do |connection|
      # integration-entitlements E1 — a connector switched off for the firm gets nothing
      connection.subscribed_to?(key) && supports?(connection, key) && connection.provider_enabled? &&
        connection.sends_for_fund?(record.try(:fund_id)) # webhook-out-v2 H1
    end
    return if subscribers.empty?

    payload = IntegrationEventPayload.build(key, record)
    subscribers.each { |connection| queue(connection, key, record, payload) }
  end

  def supports?(connection, key)
    connection.connector.supported_events.include?(key)
  rescue IntegrationProviders::Unknown
    false
  end

  def queue(connection, key, record, payload)
    attrs = { entity_id: connection.entity_id, integration_connection: connection, kind: "event_delivery", trigger: "event",
              event_name: key, subject: record, payload:, queued_at: Time.current }
    if connection.paused?
      IntegrationSyncRun.create!(attrs.merge(status: "skipped", error_message: "Paused", finished_at: Time.current))
      return
    end

    run = IntegrationSyncRun.create!(attrs.merge(status: "queued"))
    begin
      IntegrationDeliveryJob.perform_later(run.id)
    rescue StandardError => e
      Rails.logger.warn("[integrations] enqueue failed run=#{run.id} #{e.class}; the sweep will retry")
    end
  end
end
