# Starts and finishes signing in to another system, for a new connection or a reconnect — real, or
# simulated through the vendor's mock (integration-simulated-systems D4).
# openspec/changes/integration-connections — design card ②. Worked examples H2, H3, H6, E1–E4,
# E10, X1, X6, X7; simulated-systems H1, E9, E15.
class IntegrationOauthController < ApplicationController
  EXPIRED_MESSAGE = "That connection link has expired or isn't yours. Please click Connect again.".freeze
  SUPPORT_MESSAGE = "Connections can't be made while CapHive support is signed in as you.".freeze

  after_action :verify_authorized

  # X7 — Error case: an unknown connector key is a 404, never a constant lookup
  rescue_from IntegrationProviders::Unknown do
    skip_authorization
    head :not_found
  end

  # POST /integrations/:provider/connect (connection_id for a reconnect; simulated=1 for a simulated
  # connection, integration-simulated-systems D4)
  def start
    provider = IntegrationProviders.fetch(params[:provider])
    connection = params[:connection_id].present? ? policy_scope(IntegrationConnection).find(params[:connection_id]) : nil
    return start_simulated(provider, connection) if params[:simulated] == "1" || connection&.simulated?
    return refuse_support_session if support_session?

    authorize_sign_in(connection)
    raise ActiveRecord::RecordNotFound unless IntegrationProviders.connectable?(provider) # E9

    state = IntegrationOauthState.issue(session:, user: current_user, provider_key: provider.key, connection:)
    url = provider.authorize_url(state:)
    # Redirect only to the connector's own sign-in host (security item 9)
    raise ActiveRecord::RecordNotFound unless URI.parse(url).host == provider.authorize_host

    redirect_to url, allow_other_host: true, status: :see_other
  end

  # GET /integrations/oauth/:provider/callback
  def callback
    provider = IntegrationProviders.fetch(params[:provider])
    state = consume_state
    return expired unless state && state[:provider_key] == provider.key # E2, E3, E4
    return refuse_support_session if !state[:simulated] && support_session?

    connection = state[:connection_id] && policy_scope(IntegrationConnection).find(state[:connection_id])
    state[:simulated] ? authorize_simulated(provider, connection) : authorize_sign_in(connection)

    # E1 — Edge case: cancelled on the other system (checked after the state is consumed)
    return redirect_to(integration_connections_path, notice: "Connection cancelled. Nothing was saved.") if params[:error].present?

    finish_sign_in(provider, connection, simulated: state[:simulated])
  end

  private

  # A simulated sign-in shows CapHive's copy of the vendor's consent page (same host, no other site)
  def start_simulated(provider, connection)
    authorize_simulated(provider, connection)
    state = IntegrationOauthState.issue(session:, user: current_user, provider_key: provider.key, connection:, simulated: true)
    redirect_to provider.simulated_authorize_url(state:), status: :see_other
  end

  # Simulated connections follow the Simulators rule (a firm's own admin, or staff for mapped firms):
  # they hold no real grant, so a support session acting as the admin may use them too
  def authorize_simulated(provider, connection)
    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless provider.simulatable?
    raise ActiveRecord::RecordNotFound if connection && !(connection.simulated? && connection.reconnectable?)
  end

  def finish_sign_in(provider, connection, simulated: false)
    grant = provider.exchange_code(code: params[:code].to_s, simulated:, entity_id: current_user.entity_id)
    # The callback is a GET, which DatabaseSelector (config/initializers/multi_db.rb) runs on the
    # reading role with writes blocked; the sign-in's writes go to the primary explicitly. The HTTP
    # exchange above stays outside.
    connection = ActiveRecord::Base.connected_to(role: :writing) do
      if connection
        connection.reconnect!(grant, current_user) # H6
      else
        entity = current_user.entity # H2, H3, E10 — each sign-in makes a new connection
        IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: current_user)
      end
    end
    redirect_to integration_connection_path(connection), notice: "#{provider.label} connected to #{connected_to(connection)}"
  rescue IntegrationProvider::Error => e
    # X1 — Error case: the other system rejected the sign-in code
    Rails.logger.warn("[integrations] sign-in exchange failed provider=#{provider.key} error=#{e.class}")
    redirect_to integration_connections_path, alert: "#{provider.label} didn't accept the sign-in. Please click Connect again."
  end

  def consume_state
    IntegrationOauthState.consume(session:, token: params[:state], user: current_user)
  rescue IntegrationOauthState::Invalid
    nil
  end

  def expired
    skip_authorization
    redirect_to integration_connections_path, alert: EXPIRED_MESSAGE
  end

  def authorize_sign_in(connection)
    if connection
      authorize(connection, :reconnect?)
    else
      authorize(IntegrationConnection.new(entity_id: current_user.entity_id), :connect?)
    end
  end

  # X6 — Error case: no new grants while CapHive support is signed in as the client
  def support_session?
    current_user.support_user_id.present? && IntegrationConnectionPolicy.admin_with_integrations?(current_user)
  end

  def refuse_support_session
    skip_authorization
    redirect_to integration_connections_path, alert: SUPPORT_MESSAGE
  end

  def connected_to(connection)
    channel = connection.settings_hash["channel"]
    channel.presence || connection.external_account_name.presence || connection.name
  end
end
