# Which connection an inbound request belongs to (slack-capture card ②). Read-only.
# Returns [connection, nil] or [connection_or_nil, reason]; a reason with a connection is logged on it.
# Worked examples E7, X3–X7, X15.
# slack-firm-owned-app ⑤ (H7, E11, X13): a request through a firm's own app only ever considers that firm's
# connections, and only from the workspace the app is fixed to — two firms sharing a workspace never meet.
module IntegrationCaptureConnectionFinder
  module_function

  def call(provider, inbound)
    return [nil, :not_connected] if inbound.entity_id && inbound.account_key.to_s != inbound.app_account_key.to_s

    scope = IntegrationConnection.where(provider: provider.key, inbound_account_key: inbound.account_key.to_s)
    scope = scope.where(entity_id: inbound.entity_id) if inbound.entity_id
    candidates = scope.where.not(status: "disconnected").order(:connected_at, :id).to_a
    # A request signed with the simulated app's secret only reaches simulated connections (and back)
    candidates = candidates.select { |c| c.simulated? == inbound.simulated }
    return [nil, :not_connected] if candidates.empty? # X3

    on = candidates.select(&:capture_enabled?)
    return [candidates.first, :capture_off] if on.empty? # X4
    return [nil, :ambiguous_firm] if on.map(&:entity_id).uniq.size > 1 # X5

    connection = on.first # E7 — the oldest
    [connection, refusal(provider, connection)]
  end

  def refusal(provider, connection)
    return :integrations_off unless connection.entity.permissions.enable_integrations? && connection.provider_enabled? # X7
    return :needs_attention unless connection.deliverable? # X6
    return :missing_permissions unless provider.capture_ready?(connection) # X15

    nil
  end
end
