# CapHive's copy of a vendor's consent page, for simulated sign-in (integration-simulated-systems D4).
# It shows the simulated workspace's choices (Slack: its channels), then sends the browser to
# CapHive's normal sign-in callback with a single-use simulated code — or error=access_denied on
# Cancel, as the vendor does. The GET only reads (DatabaseSelector); Allow / Cancel is a POST.
# Worked examples H1, E9.
class IntegrationSimulatedConsentController < ApplicationController
  EXPIRED_MESSAGE = IntegrationOauthController::EXPIRED_MESSAGE

  after_action :verify_authorized

  rescue_from IntegrationProviders::Unknown do
    skip_authorization
    head :not_found
  end

  # GET /integration_simulators/consent/:provider?state=
  def show
    @provider = simulatable_provider
    @state = params[:state].to_s
    return expired unless valid_state?

    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    @choices = @provider.simulated_consent_choices
  end

  # POST /integration_simulators/consent/:provider (decision=allow|cancel, channel_id)
  def create
    @provider = simulatable_provider
    @state = params[:state].to_s
    return expired unless valid_state?

    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    return redirect_to(callback_url(error: "access_denied"), status: :see_other) unless params[:decision] == "allow" # E9

    picked = @provider.simulated_consent_choices.find { |c| c["value"] == params[:channel_id].to_s }
    choice = picked ? picked["choice"] : @provider.simulated_default_choice
    code = IntegrationSimulatedConsent.issue!(provider_key: @provider.key, entity_id: current_user.entity_id,
                                              user_id: current_user.id, redirect_uri: @provider.redirect_uri, choice:)
    # accounting-connectors ① — what the vendor adds to its callback (QuickBooks: realmId; Zoho: accounts-server)
    redirect_to callback_url({ code: }.merge(@provider.simulated_callback_params(entity_id: current_user.entity_id, choice:))), status: :see_other
  end

  private

  def simulatable_provider
    provider = IntegrationProviders.fetch(params[:provider])
    raise IntegrationProviders::Unknown, "not simulatable" unless provider.simulatable?

    provider
  end

  def valid_state?
    IntegrationOauthState.peek(session:, token: @state, user: current_user)[:simulated]
  rescue IntegrationOauthState::Invalid
    false
  end

  def expired
    skip_authorization
    redirect_to integration_connections_path, alert: EXPIRED_MESSAGE
  end

  def callback_url(extra)
    integration_oauth_callback_path(@provider.key, extra.merge(state: @state))
  end
end
