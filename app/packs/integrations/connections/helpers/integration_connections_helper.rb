# Presentation for Settings › Integrations (design card ⑧, Screen standards).
module IntegrationConnectionsHelper
  HEALTH = {
    "connected" => %w[Connected success],
    "sync_failing" => ["Sync failing", "warning"],
    "needs_reconnect" => ["Needs reconnecting", "danger"],
    "paused" => %w[Paused secondary],
    "disconnected" => %w[Disconnected secondary]
  }.freeze

  def integration_health_badge(connection)
    label, colour = HEALTH.fetch(connection.status, [connection.status.to_s.humanize, "secondary"])
    tag.span(label, class: "badge bg-#{colour}-subtle text-#{colour}", id: dom_id(connection, :health))
  end

  # D16 — simulated connections are always marked
  def integration_simulated_badge(connection)
    return unless connection.simulated?

    tag.span("Simulated", class: "badge bg-secondary-subtle text-secondary ms-1",
                          data: { bs_toggle: "tooltip" },
                          title: "Created by a CapHive simulator: nothing is sent to or fetched from the real system")
  end

  def integration_connected_to(connection)
    connection.settings_hash["channel"].presence || connection.external_account_name.presence || connection.name
  end

  def integration_last_activity(connection)
    at = [connection.last_success_at, connection.connected_at].compact.max
    at ? l(at) : "—"
  end
end
