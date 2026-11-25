# Adds webhook endpoints, shows their signing secret once, rotates it and reconnects an endpoint that
# refused (openspec/changes/integration-webhook-out D2, D3, D9). A form, not a sign-in: the address is
# checked here (D8) and again before every delivery (WebhookClient).
# Also adds Microsoft Teams channels (teams-alerts D1): the same form, a Workflows address, no secret.
# Worked examples H1, H4, X1–X5, X9.
class IntegrationWebhooksController < ApplicationController
  SUPPORT_MESSAGE = "Webhook endpoints can't be added while CapHive support is signed in as you.".freeze
  # The connectors added by this form (never constantized from the parameter)
  FORM_PROVIDERS = %w[webhook teams].freeze

  after_action :verify_authorized
  before_action :set_connection, only: %i[secret rotate reconnect]

  # GET /integrations/webhooks/new (simulated=1 for a simulated receiver)
  def new
    return refuse_support_session if !simulated? && support_session?

    authorize_add
    return redirect_to(integration_connections_path, alert: IntegrationProviders.not_enabled_message(provider)) unless simulated? || enabled?

    @name = ""
    @url = ""
    set_form_crumbs
  end

  # POST /integrations/webhooks — H1; X1–X3 the address checks; X4, X5 who may
  def create
    return refuse_support_session if !simulated? && support_session?

    authorize_add
    return redirect_to(integration_connections_path, alert: IntegrationProviders.not_enabled_message(provider)) unless simulated? || enabled?

    @name = params[:name].to_s.strip
    @url = params[:url].to_s.strip
    @error = name_error || (simulated? ? nil : address_error)
    return render_form_error if @error

    connection = create_endpoint
    return redirect_to secret_integration_webhook_path(connection), notice: "#{connection.name} added" if provider.signs_messages?

    redirect_to integration_connection_path(connection), notice: "#{connection.name} added. Choose its events, then send a test message."
  end

  # GET — the secret, once (D3); a reload shows that it was already shown
  def secret
    authorize @connection, :show?
    raise ActiveRecord::RecordNotFound unless @connection.connector.signs_messages?

    @secret = WebhookSecretReveal.take!(@connection, current_user)
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path,
                      @connection.name => integration_connection_path(@connection), 'Signing secret': nil }
  end

  # POST — H4: a new secret now; the old one also signs for 24 hours (D9)
  def rotate
    authorize @connection, :rotate_secret?
    secret = @connection.connector.rotate_secret!(@connection)
    WebhookSecretReveal.hold!(@connection, current_user, secret)
    SecurityEvents.record("integration.secret_rotated", user: current_user, entity_id: @connection.entity_id,
                                                        details: { "system" => @connection.provider_label, "account" => @connection.name })
    redirect_to secret_integration_webhook_path(@connection), notice: "New signing secret issued. The old one keeps working for 24 hours."
  end

  # POST — after a 410/401/403 (Needs reconnecting): the address is checked again and the endpoint
  # is Connected; the secret is kept (rotate it if the receiver lost it)
  def reconnect
    authorize @connection, :reconnect?
    return redirect_to(integration_connection_path(@connection), alert: IntegrationProviders.not_enabled_message(@connection.connector)) unless @connection.provider_enabled?

    @connection.connector.check_address!(@connection)
    @connection.with_lock { @connection.update!(status: "connected", first_failed_at: nil, last_error: nil) }
    SecurityEvents.record("integration.reconnected", user: current_user, entity_id: @connection.entity_id,
                                                     details: { "system" => @connection.provider_label, "account" => @connection.name })
    redirect_to integration_connection_path(@connection), notice: "#{@connection.name} reconnected. Send a test message to check the receiver."
  rescue WebhookAddress::Invalid => e
    redirect_to integration_connection_path(@connection), alert: e.message
  end

  private

  # X9 — another firm's endpoint is not found through the scope
  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:id])
  end

  def provider
    @provider ||= IntegrationProviders.fetch(params[:provider].presence_in(FORM_PROVIDERS) || "webhook")
  end
  helper_method :provider

  def enabled? = IntegrationProviders.enabled?(current_user.entity, provider)

  def simulated?
    params[:simulated] == "1"
  end
  helper_method :simulated?

  # Simulated receivers follow the Simulators rule (they hold no real credential); real endpoints
  # need a company admin's own session (X4, X5)
  def authorize_add
    if simulated?
      authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    else
      authorize IntegrationConnection.new(entity_id: current_user.entity_id), :add_endpoint?
    end
  end

  def set_form_crumbs
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path, provider.form_text[:title] => nil }
  end

  def render_form_error
    set_form_crumbs
    render(:new, status: :unprocessable_content)
  end

  def name_error
    return "Give the endpoint a name" if @name.blank?

    "The name can be at most 100 characters" if @name.length > 100
  end

  def address_error
    provider.check_url!(@url)
    nil
  rescue WebhookAddress::Invalid => e
    e.message
  end

  def create_endpoint
    grant, secret = provider.grant_for(name: simulated? ? "#{@name} (simulated)" : @name, url: @url, simulated: simulated?)
    entity = current_user.entity
    connection = IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: current_user)
    WebhookSecretReveal.hold!(connection, current_user, secret)
    connection
  end

  def support_session?
    current_user.support_user_id.present?
  end

  def refuse_support_session
    skip_authorization
    redirect_to integration_connections_path, alert: SUPPORT_MESSAGE
  end
end
