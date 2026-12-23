# Connects Granola with an API key (granola-notes-sync, card ①): the form, connecting, and reconnecting with a new key.
# The key is checked with Granola before anything is saved and is never shown again. Who may: a company admin of the firm
# (connect?), never while CapHive support is signed in as them — unless simulated (the Simulators rule).
# personal=1 connects the signed-in person's own Granola instead, from My profile (connect_personal?, D4).
# Worked examples H1, H7, X1–X3, X8, X9, X13.
class GranolaConnectionsController < ApplicationController
  SUPPORT_MESSAGE = "Connections can't be made while CapHive support is signed in as you.".freeze
  ALREADY = "Granola is already connected. Reconnect or disconnect it first.".freeze

  after_action :verify_authorized
  before_action :set_connection, only: %i[edit update]

  # GET /integrations/granola/new
  def new
    return refuse(SUPPORT_MESSAGE) if support_session?

    authorize_connect
    return refuse(not_enabled) unless enabled?

    set_form_crumbs
  end

  # POST /integrations/granola (api_key | simulated=1)
  def create
    return create_simulated if params[:simulated] == "1"
    return refuse(SUPPORT_MESSAGE) if support_session? # X8

    authorize_connect # X2
    return refuse(not_enabled) unless enabled? # X9

    connection = provider.connect!(owner: personal? ? current_user : current_user.entity, api_key:, user: current_user)
    redirect_to integration_connection_path(connection), notice: "Granola connected"
  rescue GranolaProvider::AlreadyConnected # X3
    refuse(ALREADY)
  rescue IntegrationProvider::Error => e
    render_form_error(:new, e)
  end

  # GET /integrations/granola/:id/edit — Reconnect: the same form for this connection
  def edit
    authorize_reconnect
    set_form_crumbs
  end

  # PATCH /integrations/granola/:id
  def update
    authorize_reconnect
    return redirect_to(integration_connection_path(@connection), alert: not_enabled) unless @connection.provider_enabled?

    provider.reconnect_with!(@connection, api_key:, user: current_user)
    redirect_to integration_connection_path(@connection), notice: "Granola reconnected"
  rescue IntegrationProvider::Error => e
    render_form_error(:edit, e)
  end

  private

  def provider = @provider ||= IntegrationProviders.fetch("granola")

  def authorize_connect = authorize(firm_connection, personal? ? :connect_personal? : :connect?)

  # The form of one's own account: asked for, or this connection's kind
  def personal? = @connection ? @connection.owner_type == "User" : params[:personal] == "1"

  # Only the key is read from the form; the owner is the signed-in user or their firm, never an id (security item 3)
  def api_key = params[:api_key].to_s.strip

  def enabled? = IntegrationProviders.enabled?(current_user.entity, provider)
  def not_enabled = IntegrationProviders.not_enabled_message(provider)
  def support_session? = current_user.support_user_id.present?
  def firm_connection = IntegrationConnection.new(entity_id: current_user.entity_id)

  # Another firm's connection, or another system's, is not found
  def set_connection
    @connection = policy_scope(IntegrationConnection).where(provider: "granola").find(params[:id])
  end

  # A simulated workspace holds no real credential, so it follows the Simulators rule. A person's own connection is
  # reconnected by that person only, simulated or not (X13)
  def authorize_reconnect
    return authorize(@connection, :reconnect?) if personal? || !@connection.simulated?

    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless @connection.reconnectable?
  end

  def create_simulated
    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    connection = provider.connect!(owner: current_user.entity, api_key: nil, user: current_user, simulated: true)
    redirect_to integration_connection_path(connection), notice: "Simulated Granola connected"
  end

  def set_form_crumbs
    @personal = personal?
    from = @personal ? { 'My profile': user_path(current_user) } : { Settings: nil, Integrations: integration_connections_path }
    @bread_crumbs = from.merge((@connection ? "Reconnect Granola" : "Connect Granola") => nil)
  end

  # A rejected key reads the same whatever Granola's code; other refusals and outages say what happened
  def render_form_error(action, error)
    @error = if error.is_a?(IntegrationProvider::Transient) then "Granola didn't answer. Nothing was saved; try again in a few minutes."
             elsif error.plain == GranolaClient::REFUSALS["INVALID_API_KEY"] then GranolaProvider::KEY_REJECTED
             else error.plain || GranolaProvider::KEY_REJECTED
             end
    set_form_crumbs
    render action, status: :unprocessable_content
  end

  def refuse(message)
    skip_authorization
    redirect_to (personal? ? user_path(current_user) : integration_connections_path), alert: message
  end
end
