# Alert emails for integration connections. Lives in the integrations pack (not EntityMailer) so core
# never references integrations constants (design "Changed during the build", log 1).
class IntegrationMailer < ApplicationMailer
  # X2 — Error case: the other system refused CapHive's access
  def needs_reconnect
    setup_defaults
    load_connection
    send_mail(subject: "Action required: reconnect #{@entity.name}'s #{@connection.provider_label} connection")
  end

  # E7 — Edge case: no success for 24 hours
  def sync_failing
    setup_defaults
    load_connection
    send_mail(subject: "#{@entity.name}'s #{@connection.provider_label} connection is failing")
  end

  private

  # Scoped to the email's entity; the link uses the firm's sub-domain only when it is a safe single
  # label (Entity#safe_sub_domain), else the main site (security item 15).
  def load_connection
    @connection = IntegrationConnection.find_by!(id: params[:integration_connection_id], entity_id: @entity.id)
    sub_domain = @entity.safe_sub_domain
    base = URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000"))
    host = sub_domain ? "#{sub_domain}.#{ENV.fetch('DOMAIN', base.host)}" : base.host
    @connection_url = integration_connection_url(@connection, host:, protocol: base.scheme, port: base.port)
  end
end
