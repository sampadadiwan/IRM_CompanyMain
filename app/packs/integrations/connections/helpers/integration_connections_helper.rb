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
    # integration-entitlements E1 — switched off for the firm says so, whatever the last status was
    return tag.span("Not enabled", class: "badge bg-warning-subtle text-warning", id: dom_id(connection, :health)) unless connection.provider_enabled?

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

  # Slack: the channel; Salesforce: the org's host; otherwise the account
  # integration-usability E1 — when a fetching connection's next scheduled pass is due (nil when it doesn't fetch
  # on its own: paused, needing reconnecting, disconnected)
  # accounting-connectors ① — the systems a portfolio company's books connect from (Xero first, then the rest)
  def integration_company_books_providers
    IntegrationProviders.all.select { |p| !p.coming_soon? && p.owner_types.include?("Investor") && p.maps_accounts? }
  end

  def integration_next_sync(connection)
    return nil unless connection.connector.pull? && connection.connector.scheduled_passes? && connection.deliverable?

    last = connection.last_pass_started_at || connection.connected_at
    [last + connection.connector.pass_interval, Time.current].max
  end

  # Reconnect signs in again, except for endpoints added by a form (webhook), which re-check the address
  def integration_reconnect_path(connection)
    return reconnect_integration_webhook_path(connection) if connection.connector.connect_by_form?
    return edit_granola_connection_path(connection) if connection.connector.connect_by_key?

    integration_connect_path(connection.provider, connection_id: connection.id)
  end

  # granola-notes-sync ① — a key connector's Reconnect opens its key form (GET); the others start at once (POST)
  def integration_reconnect_method(connection) = connection.connector.connect_by_key? ? :get : :post

  # Try a simulated connection (a POST): a key connector has no consent page, so it connects straight away
  def integration_simulate_path(provider)
    provider.connect_by_key? ? granola_connections_path(simulated: 1) : integration_connect_path(provider.key, simulated: 1)
  end

  def integration_connected_to(connection)
    settings = connection.settings_hash
    settings["channel"].presence || URI.parse(settings["instance_url"].to_s).host.presence ||
      connection.external_account_name.presence || connection.name
  rescue URI::InvalidURIError
    connection.external_account_name.presence || connection.name
  end

  # An amount from another system: ISO code and that currency's grouping ("INR 2,00,00,000"), as in the
  # integration messages; the firm's currency when the other system sent none
  def integration_amount(amount, currency, fallback)
    return "—" if amount.blank?

    money = Money.from_amount(amount.to_d, currency.presence || fallback.presence || "INR")
    grouped = money_to_currency(money, {}, true, decimals: 0).sub(/\A[^\d-]+/, "")
    label = "#{money.currency.iso_code} #{grouped}"
    return label if currency.present?

    tag.span(label, data: { bs_toggle: "tooltip" }, title: "Salesforce sent no currency; shown in the firm's currency")
  end

  def integration_last_activity(connection)
    at = [connection.last_success_at, connection.connected_at].compact.max
    at ? l(at) : "—"
  end
end
