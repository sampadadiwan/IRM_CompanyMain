# Tally connections (accounting-connectors ④): connect a portfolio company by naming its company in Tally, upload
# Tally's export on the connection page, and (simulated connections) download the simulated company's sample export.
# Connecting: a company admin of the firm (send_connect_link?, as for Xero's direct connect), never while CapHive support
# is signed in as them — unless simulated (the Simulators rule). Uploading: whoever may change the connection (update?).
class TallyConnectionsController < ApplicationController
  SUPPORT_MESSAGE = "Connections can't be made while CapHive support is signed in as you.".freeze

  before_action :set_connection, only: %i[upload sample]
  after_action :verify_authorized

  # POST /integrations/tally (owner_id, company_name | simulated=1)
  def create
    simulated = params[:simulated] == "1"
    owner = owner_from_params
    if simulated
      authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    else
      return refuse(SUPPORT_MESSAGE, owner) if current_user.support_user_id.present?

      authorize owner, :send_connect_link?, policy_class: IntegrationConnectionPolicy
      # integration-entitlements — a real Tally connection only while Tally is enabled for the firm
      return refuse(IntegrationProviders.not_enabled_message(provider), owner) unless IntegrationProviders.enabled?(current_user.entity, provider)
    end
    name = simulated ? TallyProvider::SIMULATED_COMPANY : params[:company_name].to_s.squish
    return refuse("Name the company as it appears in Tally", owner) if name.blank? || name.length > 100

    connection = provider.connect!(owner:, company_name: name, user: current_user, simulated:)
    redirect_to integration_connection_path(connection), notice: "Tally connected to #{connection.external_account_name}. Upload its export to bring in the books."
  rescue IntegrationOrganisationChoice::Taken => e
    refuse("That Tally company is already connected to #{e.owner_name}.", owner)
  end

  # POST /integrations/tally/:id/upload (files[])
  def upload
    authorize @connection, :update?
    raise ActiveRecord::RecordNotFound unless @connection.connector.uploads_exports?
    return redirect_to(integration_connection_path(@connection), alert: "#{@connection.name} isn't connected") unless @connection.deliverable?
    return redirect_to(integration_connection_path(@connection), alert: IntegrationProviders.not_enabled_message(provider)) unless @connection.provider_enabled?

    files = Array(params[:files]).select { |f| f.respond_to?(:read) }
    provider.upload!(@connection, files, user: current_user)
    redirect_to integration_connection_path(@connection, tab: "activity"),
                notice: "Export received (#{files.size} #{'file'.pluralize(files.size)}). Activity shows the result; new ledgers appear on the Mapping tab."
  rescue TallyExportParser::Invalid => e
    redirect_to integration_connection_path(@connection), alert: e.plain
  end

  # GET /integrations/tally/:id/sample?part=masters|day_book — a simulated company's export, as Tally writes it
  def sample
    authorize @connection, :show?
    raise ActiveRecord::RecordNotFound unless @connection.simulated? && @connection.connector.uploads_exports?

    files = provider.sample_export(@connection)
    name = params[:part] == "day_book" ? "DayBook.xml" : "Master.xml"
    send_data files.fetch(name), filename: name, type: "application/xml", disposition: "attachment"
  end

  private

  def provider = @provider ||= IntegrationProviders.fetch("tally")

  def set_connection
    @connection = policy_scope(IntegrationConnection).where(provider: "tally").find(params[:id])
  end

  # A portfolio company of the signed-in admin's firm; a simulated connection without one takes the firm's first
  def owner_from_params
    companies = policy_scope(Investor).where(entity_id: current_user.entity_id, category: "Portfolio Company")
    return companies.find(params[:owner_id]) if params[:owner_id].present?
    raise ActiveRecord::RecordNotFound unless params[:simulated] == "1"

    companies.order(:id).first || raise(ActiveRecord::RecordNotFound)
  end

  def refuse(message, owner)
    skip_authorization
    redirect_to(owner ? investor_path(owner) : integration_connections_path, alert: message)
  end
end
