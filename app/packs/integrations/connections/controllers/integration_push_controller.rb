# POST /integrations/push/:id — Instant sync (openspec/changes/integration-instant-sync H2, E1–E3, X1–X4).
# Sessionless (no sign-in, cookies or CSRF), like the Slack inbound endpoint: the connection's push token in the
# X-CapHive-Token header (or Authorization: Bearer) is the credential. The body is never read (D1).
class IntegrationPushController < ActionController::API
  def create
    connection = IntegrationConnection.not_disconnected.find_by(id: params[:id].to_s.first(20).to_i)
    token = request.headers["X-CapHive-Token"].presence || request.authorization.to_s[/\ABearer\s+(.+)\z/, 1]
    # X1, X2 — an unknown connection and a wrong token look the same
    return refuse(connection) unless connection&.connector&.push_sync? && IntegrationPush.valid?(connection, token)
    # E3 — accepted, but nothing to do while it can't fetch
    return render(json: { status: "not_syncing", reason: not_syncing(connection) }, status: :conflict) if not_syncing(connection)

    render json: { status: IntegrationPush.nudge!(connection) == :now ? "syncing" : "queued" }, status: :accepted
  rescue IntegrationProviders::Unknown
    head :unauthorized
  end

  private

  def not_syncing(connection)
    return "Integrations switched off" unless connection.entity.permissions.enable_integrations? && connection.provider_enabled?
    return "Paused" if connection.paused?

    "Not connected" unless connection.deliverable?
  end

  def refuse(connection)
    Rails.logger.info("[integrations] push refused connection=#{connection&.id || 'unknown'} ip=#{request.remote_ip}")
    head :unauthorized
  end
end
