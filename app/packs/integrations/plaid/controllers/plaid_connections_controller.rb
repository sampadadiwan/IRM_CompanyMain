# A fund's bank feed sign-in (openspec/changes/plaid-bank-feed, design ①, D2). Plaid's sign-in is Link — a popup that
# hands the browser a public token — so this controller, not the OAuth one, makes the Link token and exchanges the
# token. A simulated bank (demos, tests) goes through CapHive's copy of Link (simulated_link) and Plaid's sandbox token
# flow against the in-process mock, with the same exchange code.
# - Connect: a company admin of the fund's firm, Integrations on, a USD fund (connect_bank_feed?), Plaid enabled for the
#   firm and set up in this region — never while CapHive support is signed in as the admin (X2). A simulated bank needs
#   the Simulators rule instead (IntegrationSimulatorPolicy#simulate?), like every connector's simulated connection.
# - Reconnect: the connection's own reconnect? (needs reconnecting / sync failing), same support rule.
# Worked examples H1, H3, E4–E8, X1–X4, S1, S3, S4.
class PlaidConnectionsController < ApplicationController
  SUPPORT_MESSAGE = "Bank connections can't be made while CapHive support is signed in as you".freeze
  FAILED_MESSAGE = "Plaid couldn't finish connecting. Try again.".freeze

  after_action :verify_authorized

  # POST /integrations/plaid/link_token (fund_id | connection_id) — JSON for plaid_link_controller.js (real Link only)
  def link_token
    connection = reconnecting_connection
    if connection
      authorize connection, :reconnect_bank_feed?
    else
      fund = load_fund
      return render(json: { error: SUPPORT_MESSAGE }, status: :forbidden) if support_session_for?(fund)

      authorize fund, :connect_bank_feed?, policy_class: IntegrationConnectionPolicy
      return render(json: { error: IntegrationProviders.not_enabled_message(provider) }, status: :forbidden) unless real_connect_allowed?
    end
    render json: { link_token: provider.link_token(user: current_user, connection:) }
  rescue IntegrationProvider::Error => e
    Rails.logger.warn("[plaid] link token failed user=#{current_user.id} #{e.class}")
    render json: { error: FAILED_MESSAGE }, status: :unprocessable_content
  end

  # GET /integrations/plaid/simulated_link (fund_id | connection_id, capital_call_id) — CapHive's copy of Link (H1, E5, E6, X4)
  def simulated_link
    @connection = reconnecting_connection
    @fund = @connection ? @connection.owner : load_fund
    authorize_simulated(@fund, @connection)
    @capital_call = return_call(@fund)
    # E8 — the same Link token request the real popup makes, recorded in the simulator's call log
    provider.link_token(user: current_user, connection: @connection, simulated: true)
    @institutions = PlaidMockApi::INSTITUTIONS
    @accounts = PlaidMockApi::ACCOUNTS
    # E41, E42 — each fund has its own account: show which ones other funds already read, and tick the first free one
    @accounts_taken = provider.simulated_accounts_taken(@fund.entity_id)
    @default_mask = provider.free_simulated_mask(@fund.entity_id)
  end

  # POST /integrations/plaid — connect (public_token from Link, or simulated=1 with the chosen test bank), reconnect
  # (connection_id) or cancel (cancelled=1)
  def create
    simulated = params[:simulated] == "1"
    connection = reconnecting_connection
    fund = connection ? connection.owner : load_fund
    call = return_call(fund)
    return cancelled(fund, call, connection, simulated) if params[:cancelled] == "1"
    return reconnect(connection, call, simulated) if connection

    if simulated
      authorize_simulated(fund, nil)
      public_token = provider.simulated_public_token(entity_id: fund.entity_id, institution_id: params[:institution_id].to_s)
    else
      return refuse(SUPPORT_MESSAGE, fund, call) if support_session_for?(fund)

      authorize fund, :connect_bank_feed?, policy_class: IntegrationConnectionPolicy
      return refuse(IntegrationProviders.not_enabled_message(provider), fund, call) unless real_connect_allowed?

      public_token = params[:public_token].to_s
    end
    connection = provider.connect!(fund:, public_token:, user: current_user, simulated:,
                                   institution_name: simulated ? institution_name(params[:institution_id]) : params[:institution_name].to_s.first(60),
                                   **chosen_accounts(simulated))
    redirect_to back_to(call, connection), notice: "#{connection.external_account_name} connected. Reading the last 90 days of deposits now."
  rescue PlaidProvider::AlreadyConnected => e
    redirect_to back_to(call, nil, fund), alert: e.plain # E4
  rescue IntegrationProvider::Error => e
    Rails.logger.warn("[plaid] connect failed user=#{current_user.id} #{e.class}: #{e.message.truncate(80)}")
    redirect_to back_to(call, nil, fund), alert: FAILED_MESSAGE # X4
  end

  private

  def provider = @provider ||= IntegrationProviders.fetch("plaid")

  # A fund of the signed-in user's firm that the user can see (S1 — another firm's fund is not found)
  def load_fund
    policy_scope(Fund).where(entity_id: current_user.entity_id).find(params[:fund_id])
  end

  # The firm's Plaid connection being reconnected, or nil
  def reconnecting_connection
    return nil if params[:connection_id].blank?

    policy_scope(IntegrationConnection).where(provider: "plaid").find(params[:connection_id])
  end

  # The call whose Reconciliation tab to return to (same fund), or nil
  def return_call(fund)
    return nil if params[:capital_call_id].blank? || fund.nil?

    policy_scope(CapitalCall).find_by(id: params[:capital_call_id], fund_id: fund.id)
  end

  # Simulated banks: the Simulators rule for the firm, and still only a USD fund of the firm (E1)
  def authorize_simulated(fund, connection)
    authorize current_user.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise Pundit::NotAuthorizedError, "not a USD fund" unless fund.entity_id == current_user.entity_id && PlaidProvider.fund_owner?(fund)
    raise Pundit::NotAuthorizedError, "not a simulated connection" if connection && !connection.simulated?
  end

  # X2 — a real bank connection is a long-lived grant: never while support is signed in as the admin
  def support_session_for?(_fund) = current_user.support_user_id.present?

  # Plaid set up in this region (D10) and switched on for the firm (D11)
  def real_connect_allowed?
    IntegrationProviders.connectable?(provider) && IntegrationProviders.enabled?(current_user.entity, provider)
  end

  # H3 — the bank login was repaired in Link's update mode (or the simulated page): prove it, then clear the status
  def reconnect(connection, call, simulated)
    if simulated
      authorize_simulated(connection.owner, connection)
    else
      return refuse(SUPPORT_MESSAGE, connection.owner, call) if support_session_for?(connection.owner)

      authorize connection, :reconnect_bank_feed?
    end
    # E7 — a healthy connection whose consent isn't ending has nothing to repair
    raise Pundit::NotAuthorizedError, "connection is not broken" unless connection.reconnectable? || PlaidProvider.consent_ending?(connection)

    provider.reconnect_with!(connection, user: current_user)
    redirect_to back_to(call, connection), notice: "#{connection.external_account_name} reconnected. Reading what was missed now."
  rescue IntegrationProvider::Refused
    redirect_to back_to(call, connection), alert: "The bank still refuses CapHive's access. Sign in again in Plaid's window."
  end

  # E5 — the popup (or CapHive's copy of it) was closed: nothing is saved
  def cancelled(fund, call, connection, simulated)
    if simulated
      authorize_simulated(fund, connection)
    elsif connection
      authorize connection, :reconnect_bank_feed?
    else
      authorize fund, :connect_bank_feed?, policy_class: IntegrationConnectionPolicy
    end
    redirect_to back_to(call, connection, fund), notice: "Connection cancelled"
  end

  def refuse(message, fund, call)
    skip_authorization
    redirect_to back_to(call, nil, fund), alert: message
  end

  def back_to(call, connection, _fund = nil)
    return capital_call_path(call, tab: "reconciliation-tab") if call
    return integration_connection_path(connection) if connection

    integration_connections_path
  end

  # The simulated page's choices; never constantized or echoed beyond the fixed list
  def institution_name(id) = PlaidMockApi::INSTITUTIONS.find { |iid, _| iid == id.to_s }&.last || "Bank"

  # E6 — the accounts ticked in Link: real Link sends account ids (its metadata); the simulated page sends masks, since
  # the mock's account ids depend on the item the exchange is about to create
  def chosen_accounts(simulated)
    ids = Array(params[:account_ids]).map(&:to_s).compact_blank.first(10)
    simulated ? { account_masks: ids } : { account_ids: ids }
  end
end
