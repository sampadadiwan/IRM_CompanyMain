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
    # Only a connection of this system can be signed in to it again
    connection = params[:connection_id].present? ? policy_scope(IntegrationConnection).where(provider: provider.key).find(params[:connection_id]) : nil
    @owner = owner_for(provider, connection)
    return start_simulated(provider, connection) if params[:simulated] == "1" || connection&.simulated?
    return refuse_support_session if support_session?

    authorize_sign_in(connection)
    raise ActiveRecord::RecordNotFound unless IntegrationProviders.connectable?(provider) # E9
    return redirect_to(integration_connections_path, alert: IntegrationProviders.not_enabled_message(provider)) unless enabled?(provider)

    # crm-connectors-hubspot-dynamics S3, X7 — the connector's sign-in input (Dynamics: the org URL), checked before
    # any state or redirect
    extra = sign_in_extra(provider, connection)
    return redirect_to(integration_connections_path, alert: @sign_in_refusal) unless extra

    state = IntegrationOauthState.issue(session:, user: current_user, provider_key: provider.key, connection:, owner_id: @owner&.id, extra:)
    url = provider.authorize_url_for(state:, extra:)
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
    @owner = owner_from_state(state)
    state[:simulated] ? authorize_simulated(provider, connection) : authorize_sign_in(connection)
    # integration-entitlements X2 — switched off between the start and the return
    return redirect_to(integration_connections_path, alert: IntegrationProviders.not_enabled_message(provider)) unless state[:simulated] || enabled?(provider)

    # E1 — Edge case: cancelled on the other system (checked after the state is consumed)
    return redirect_to(integration_connections_path, notice: "Connection cancelled. Nothing was saved.") if params[:error].present?

    finish_sign_in(provider, connection, simulated: state[:simulated], extra: state[:extra])
  end

  private

  def enabled?(provider) = IntegrationProviders.enabled?(current_user.entity, provider)

  # The connector's checked sign-in input, or nil with @sign_in_refusal set to its plain words
  def sign_in_extra(provider, connection)
    provider.sign_in_extra(params, connection, entity: current_user.entity)
  rescue IntegrationProvider::Rejected => e
    @sign_in_refusal = e.plain || e.message
    nil
  end

  # A simulated sign-in shows CapHive's copy of the vendor's consent page (same host, no other site)
  def start_simulated(provider, connection)
    authorize_simulated(provider, connection)
    state = IntegrationOauthState.issue(session:, user: current_user, provider_key: provider.key, connection:, simulated: true,
                                        owner_id: @owner&.id)
    redirect_to provider.simulated_authorize_url(state:), status: :see_other
  end

  # Simulated connections follow the Simulators rule (a firm's own admin, or staff for mapped firms):
  # they hold no real grant, so a support session acting as the admin may use them too
  def authorize_simulated(provider, connection)
    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless provider.simulatable?
    raise ActiveRecord::RecordNotFound if connection && !(connection.simulated? && connection.reconnectable?)
    # xero-fund-ledger-sync E1 — a fund's books only once its ledger is on, or (xero-statements-funds E1) its statements are set up
    raise ActiveRecord::RecordNotFound if @owner.is_a?(Fund) && !XeroLedgerProvider.fund_books?(@owner)
  end

  def finish_sign_in(provider, connection, simulated: false, extra: {})
    # accounting-connectors ① — what the vendor adds to the callback (QuickBooks: realmId), checked by the connector
    extra = (extra || {}).merge(provider.callback_params(params))
    grant = provider.exchange_code_for(code: params[:code].to_s, simulated:, entity_id: current_user.entity_id, extra:)
    return finish_with_organisation(provider, connection, grant) if provider.chooses_organisation?

    # The callback is a GET, which DatabaseSelector (config/initializers/multi_db.rb) runs on the
    # reading role with writes blocked; the sign-in's writes go to the primary explicitly. The HTTP
    # exchange above stays outside.
    connection = ActiveRecord::Base.connected_to(role: :writing) do
      if connection
        connection.reconnect!(grant, current_user) # H6
      else
        entity = current_user.entity # H2, H3, E10 — each sign-in makes a new connection
        IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: current_user)
      end.tap { |made| after_connect(provider, made, simulated) }
    end
    redirect_to integration_connection_path(connection), notice: connected_notice(provider, connection)
  rescue IntegrationConnection::WrongAccount => e # crm-connectors-hubspot-dynamics X16 — the grant is not stored
    redirect_to(connection ? integration_connection_path(connection) : integration_connections_path, alert: e.plain)
  rescue IntegrationProvider::Error => e
    # X1 — Error case: the other system rejected the sign-in code; slack-firm-owned-app X5, X6 — or the connector's own words
    Rails.logger.warn("[integrations] sign-in exchange failed provider=#{provider.key} error=#{e.class}")
    plain = e.plain if e.is_a?(IntegrationProvider::SignInRefused)
    redirect_to integration_connections_path, alert: plain || "#{provider.label} didn't accept the sign-in. Please click Connect again."
  end

  # slack-firm-owned-app D6, D7 — the connector's own follow-up (Slack: the first real connect fixes the firm's
  # workspace), then the welcome where the connector posts one (a refused welcome is recorded like a refused
  # test message and never undoes the connection). Simulated sign-ins are unchanged: no welcome.
  def after_connect(provider, connection, simulated)
    provider.connected(connection, simulated:)
    @welcome = IntegrationConnectionTestMessage.call(connection, user: current_user) if provider.welcome_on_connect? && !simulated
  end

  def connected_notice(provider, connection)
    notice = "#{provider.label} connected to #{connected_to(connection)}"
    return notice unless @welcome

    @welcome.sent ? "#{notice}. A welcome message was posted there." : "#{notice}. The welcome message wasn't posted: #{@welcome.message}"
  end

  # xero-connector D4 — the sign-in lists organisations: one connects; several wait for a choice;
  # a reconnect must see the connection's own organisation
  def finish_with_organisation(provider, connection, grant)
    tenants = Array(grant.settings["tenants"])
    if connection
      tenant = tenants.find { |t| t["tenant_id"] == connection.external_account_id }
      return redirect_to(integration_connection_path(connection), alert: "That #{provider.vendor_name} sign-in can't see #{connection.external_account_name}.") unless tenant

      ActiveRecord::Base.connected_to(role: :writing) { connection.reconnect!(provider.grant_for(grant, tenant, connection.owner), current_user) }
      return redirect_to(integration_connection_path(connection), notice: "#{provider.label} reconnected")
    end
    raise ActiveRecord::RecordNotFound unless @owner

    if tenants.size > 1
      id = IntegrationOrganisationChoice.hold!("provider" => provider.key, "entity_id" => @owner.entity_id, "owner_id" => @owner.id,
                                               "owner_type" => @owner.class.name,
                                               "user_id" => current_user.id, "grant" => IntegrationOrganisationChoice.serialise_grant(grant))
      return redirect_to(integration_organisation_choice_path(id))
    end

    connected = ActiveRecord::Base.connected_to(role: :writing) do
      IntegrationOrganisationChoice.connect!(provider:, grant:, tenant: tenants.first, owner: @owner, user: current_user)
    end
    redirect_to integration_connection_path(connected), notice: "#{provider.label} connected to #{tenants.first['name']}"
  rescue IntegrationOrganisationChoice::Taken => e
    redirect_to(@owner.is_a?(Fund) ? fund_ledger_setting_path(fund_id: @owner.id) : investor_path(@owner),
                alert: "That #{provider.organisation_phrase} is already connected to #{e.owner_name}.")
  end

  # Connectors owned by a portfolio company (Xero) or a fund (xero_ledger) take it from the request (start) — never
  # for the firm
  def owner_for(provider, connection)
    return connection.owner if connection
    return nil if provider.owner_types.include?("Entity")
    return policy_scope(Fund).where(entity_id: current_user.entity_id).find(params[:owner_id]) if provider.owner_types.include?("Fund")

    policy_scope(Investor).where(entity_id: current_user.entity_id, category: "Portfolio Company").find(params[:owner_id])
  end

  def owner_from_state(state)
    return nil unless state[:owner_id]

    provider = IntegrationProviders.fetch(state[:provider_key])
    return Fund.find_by(id: state[:owner_id], entity_id: current_user.entity_id) if provider.owner_types.include?("Fund")

    Investor.find_by(id: state[:owner_id], entity_id: current_user.entity_id, category: "Portfolio Company")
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
    elsif @owner.is_a?(Fund)
      authorize(@owner, :connect_fund_books?, policy_class: IntegrationConnectionPolicy)
    elsif @owner
      authorize(@owner, :send_connect_link?, policy_class: IntegrationConnectionPolicy)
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
