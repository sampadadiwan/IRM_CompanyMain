# Connect links (xero-connector card ①, D2, D3).
# - create: a company admin sends a portfolio company's founder a link (signed in; send_connect_link?).
# - show / start / simulated consent / callback / choose: the founder's pages. Public: the link (or the
#   held organisation choice it started) is the only credential; they reveal the fund's and the company's
#   names, nothing else, and act only through a valid, unused link. Excluded from verify_authorized for
#   that reason. Worked examples H1–H3, E1–E4, X1–X5.
class IntegrationConnectLinksController < ApplicationController
  PUBLIC = %w[show start simulated_consent simulated_allow callback choose chosen upload].freeze
  EXPIRED = "This link has expired. Ask %<fund>s for a new one.".freeze
  SUPPORT_MESSAGE = "Connect links can't be sent while CapHive support is signed in as you.".freeze

  skip_before_action :authenticate_user!, if: -> { action_name.in?(PUBLIC) }
  skip_after_action :verify_authorized, if: -> { action_name.in?(PUBLIC) }
  layout "devise", if: -> { action_name.in?(PUBLIC) }

  # POST /integration_connect_links (investor_id, email, provider, simulated) — H1, X2, X4, X5
  def create
    investor = Investor.find_by(id: params[:investor_id], entity_id: current_user.entity_id)
    return refuse(SUPPORT_MESSAGE) if current_user.support_user_id.present? && investor
    raise ActiveRecord::RecordNotFound unless investor

    authorize investor, :send_connect_link?, policy_class: IntegrationConnectionPolicy
    provider = IntegrationProviders.fetch(params[:provider].presence || "xero")
    raise ActiveRecord::RecordNotFound unless provider.owner_types.include?("Investor") # links are for a company's own system

    simulated = params[:simulated] == "1" && provider.simulatable? && IntegrationSimulatorPolicy.new(current_user, current_user.entity).simulate?
    raise ActiveRecord::RecordNotFound unless simulated || IntegrationProviders.connectable?(provider)
    return refuse(IntegrationProviders.not_enabled_message(provider)) unless simulated || IntegrationProviders.enabled?(current_user.entity, provider)

    link, token = IntegrationConnectLink.issue!(entity: current_user.entity, investor:, provider: provider.key, email: params[:email].to_s,
                                                user: current_user)
    link.update_columns(simulated:) if simulated
    IntegrationMailer.with(entity_id: link.entity_id, link_id: link.id, token:).connect_link.deliver_later
    redirect_to investor_path(investor),
                notice: "Connect link sent to #{link.email} (valid until #{I18n.l(link.expires_at.to_date, format: :email, locale: :en)})"
  rescue ActiveRecord::RecordInvalid => e
    redirect_to investor_path(investor), alert: e.record.errors.full_messages.to_sentence
  end

  # GET /integrations/connect/:token — E1–E3
  def show
    @link = IntegrationConnectLink.find_valid(params[:token])
    return expired unless @link

    # integration-portfolio-scale § 2 — first opened (a GET: the write goes to the primary explicitly)
    ActiveRecord::Base.connected_to(role: :writing) { @link.mark_opened! }
    @token = params[:token]
    # accounting-connectors ④ — books that arrive as an export (Tally): the founder uploads it here instead of signing in
    render :upload if @link.connector.uploads_exports?
  end

  # POST /integrations/connect/:token/upload (company_name, files[]) — Tally: the link connects the company and brings
  # in its first export; the link is used up only when both succeed
  def upload
    link = IntegrationConnectLink.find_valid(params[:token])
    return expired unless link && !switched_off?(link)

    provider = link.connector
    raise ActiveRecord::RecordNotFound unless provider.uploads_exports?

    result = provider.read_export(Array(params[:files]).select { |f| f.respond_to?(:read) })
    name = result.company.presence || params[:company_name].to_s.squish.presence
    return upload_again(link, "Name the company as it appears in Tally") if name.blank? || name.length > 100

    @connection = ActiveRecord::Base.connected_to(role: :writing) do
      IntegrationConnectLink.transaction do
        connection = provider.connect!(owner: link.investor, company_name: name, user: link.sent_by, simulated: link.simulated, link:)
        raise IntegrationOrganisationChoice::Expired, "link used" unless link.consume!(connection)

        connection
      end
    end
    provider.upload!(@connection, result, user: link.sent_by)
    @link = link
    render :done
  rescue TallyExportParser::Invalid => e
    upload_again(link, e.plain)
  rescue IntegrationOrganisationChoice::Taken => e
    @message = "That #{provider.organisation_phrase} is already connected to #{e.owner_name}."
    render :failed
  rescue IntegrationOrganisationChoice::Expired
    expired
  end

  # POST /integrations/connect/:token — to Xero (or the simulated consent page)
  def start
    link = IntegrationConnectLink.find_valid(params[:token])
    return expired unless link && !switched_off?(link)

    provider = link.connector
    return redirect_to(connect_link_path(params[:token]), status: :see_other) if provider.uploads_exports? # no sign-in (Tally)

    state = IntegrationOauthState.issue_for_link(session:, link:)
    return redirect_to(simulated_connect_link_consent_path(params[:token], state:), status: :see_other) if link.simulated

    redirect_to connector_authorize_url(provider, state), allow_other_host: true, status: :see_other
  end

  # GET /integrations/connect/:token/simulated — the simulated Xero's consent page for a link
  def simulated_consent
    @link = IntegrationConnectLink.find_valid(params[:token])
    return expired unless @link&.simulated

    IntegrationOauthState.peek_for_link(session:, token: params[:state])
    @provider = @link.connector
    @choices = @provider.simulated_consent_choices
    @state = params[:state]
    @token = params[:token]
  rescue IntegrationOauthState::Invalid
    expired
  end

  def simulated_allow
    link = IntegrationConnectLink.find_valid(params[:token])
    return expired unless link&.simulated

    provider = link.connector
    callback = connect_link_callback_path(provider.key, state: params[:state])
    return redirect_to("#{callback}&error=access_denied", status: :see_other) unless params[:decision] == "allow" # E4

    picked = provider.simulated_consent_choices.find { |c| c["value"] == params[:choice].to_s }
    choice = picked ? picked["choice"] : provider.simulated_default_choice
    code = IntegrationSimulatedConsent.issue!(provider_key: provider.key, entity_id: link.entity_id, user_id: nil,
                                              redirect_uri: provider.link_redirect_uri, choice:)
    extra = provider.simulated_callback_params(entity_id: link.entity_id, choice:) # as the vendor adds (QuickBooks: realmId)
    redirect_to "#{callback}&#{URI.encode_www_form({ 'code' => code }.merge(extra))}", status: :see_other
  end

  # GET /integrations/connect/:provider/callback — H2, H3, E4
  def callback
    state = IntegrationOauthState.consume_for_link(session:, token: params[:state])
    link = IntegrationConnectLink.find_by(id: state[:link_id])
    return expired unless link&.usable? && link.provider == params[:provider] && state[:provider_key] == link.provider
    return expired if switched_off?(link)
    return render(:cancelled) if params[:error].present?

    provider = link.connector
    grant = provider.exchange_code_for(code: params[:code].to_s, simulated: link.simulated, entity_id: link.entity_id,
                                       extra: provider.callback_params(params), redirect_uri: provider.link_redirect_uri)
    tenants = Array(grant.settings["tenants"])
    return connect_and_finish(link, provider, grant, tenants.first) if tenants.size == 1

    id = IntegrationOrganisationChoice.hold!("provider" => provider.key, "entity_id" => link.entity_id, "owner_id" => link.investor_id,
                                             "link_id" => link.id, "grant" => IntegrationOrganisationChoice.serialise_grant(grant))
    redirect_to connect_link_choose_path(id)
  rescue IntegrationOauthState::Invalid
    expired
  rescue IntegrationProvider::Error => e
    Rails.logger.warn("[integrations] link sign-in failed link=#{link&.id} error=#{e.class}")
    @message = "#{link&.connector&.vendor_name || 'Xero'} didn't accept the sign-in. Please open the link again."
    render :failed
  end

  # GET /integrations/connect/choose/:id — H3
  def choose
    @payload = IntegrationOrganisationChoice.fetch(params[:id])
    link = @payload && IntegrationConnectLink.find_by(id: @payload["link_id"])
    return expired unless link&.usable?

    @link = link
    @tenants = Array(@payload.dig("grant", "settings", "tenants"))
    @action = connect_link_chosen_path(params[:id])
  end

  def chosen
    payload = IntegrationOrganisationChoice.take!(params[:id])
    link = IntegrationConnectLink.find_by(id: payload["link_id"])
    return expired unless link&.usable?

    tenant = Array(payload.dig("grant", "settings", "tenants")).find { |t| t["tenant_id"] == params[:tenant_id].to_s }
    return expired unless tenant

    connect_and_finish(link, link.connector, IntegrationOrganisationChoice.grant_from(payload), tenant)
  rescue IntegrationOrganisationChoice::Expired
    expired
  end

  private

  # H2 — the connection belongs to the company; the link is used up; X1 — organisation taken
  def connect_and_finish(link, provider, grant, tenant)
    grant = grant.with(settings: grant.settings.merge("connected_via_link" => link.id))
    @connection = ActiveRecord::Base.connected_to(role: :writing) do
      IntegrationConnectLink.transaction do
        connection = IntegrationOrganisationChoice.connect!(provider:, grant:, tenant:, owner: link.investor, user: link.sent_by)
        raise IntegrationOrganisationChoice::Expired, "link used" unless link.consume!(connection)

        connection
      end
    end
    @link = link
    render :done
  rescue IntegrationOrganisationChoice::Taken => e
    @message = "That #{provider.organisation_phrase} is already connected to #{e.owner_name}."
    render :failed
  rescue IntegrationOrganisationChoice::Expired
    expired
  end

  # integration-entitlements X3 — a real link stops working while its connector is off for the fund's firm
  def switched_off?(link)
    !link.simulated && !IntegrationProviders.enabled?(link.entity, link.provider)
  end

  # Only ever the connector's own sign-in host (the link decides which connector, never the URL)
  def connector_authorize_url(provider, state)
    url = provider.authorize_url(state:, redirect_uri: provider.link_redirect_uri)
    raise ActiveRecord::RecordNotFound unless URI.parse(url).host == provider.authorize_host

    url
  end

  def expired
    @fund = IntegrationConnectLink.find_by(token_digest: IntegrationConnectLink.digest(params[:token]))&.entity&.name if params[:token].present?
    @message = format(EXPIRED, fund: @fund.presence || "the fund")
    render :expired, status: :ok
  end

  def upload_again(link, message)
    @link = link
    @token = params[:token]
    @error = message
    render :upload, status: :unprocessable_content
  end

  def refuse(message)
    skip_authorization
    redirect_back_or_to(integration_connections_path, alert: message)
  end
end
