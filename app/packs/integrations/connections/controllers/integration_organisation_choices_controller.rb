# The organisation step after an admin's sign-in that lists several (xero-connector card ②, H3 admin half).
# Only the admin who signed in may choose; the held grant is used once.
class IntegrationOrganisationChoicesController < ApplicationController
  after_action :verify_authorized

  def show
    @payload = IntegrationOrganisationChoice.fetch(params[:id])
    return expired unless @payload && @payload["user_id"] == current_user.id

    @owner = owner_of(@payload)
    authorize_owner(@owner)
    @tenants = Array(@payload.dig("grant", "settings", "tenants"))
    @action = integration_organisation_choice_path(params[:id])
    render "integration_connect_links/choose"
  end

  def create
    payload = IntegrationOrganisationChoice.fetch(params[:id])
    return expired unless payload && payload["user_id"] == current_user.id

    owner = owner_of(payload)
    authorize_owner(owner)
    payload = IntegrationOrganisationChoice.take!(params[:id])
    tenant = Array(payload.dig("grant", "settings", "tenants")).find { |t| t["tenant_id"] == params[:tenant_id].to_s }
    return expired unless tenant

    provider = IntegrationProviders.fetch(payload["provider"])
    connection = IntegrationOrganisationChoice.connect!(provider:, grant: IntegrationOrganisationChoice.grant_from(payload), tenant:,
                                                        owner:, user: current_user)
    redirect_to integration_connection_path(connection), notice: "#{provider.label} connected to #{tenant['name']}"
  rescue IntegrationOrganisationChoice::Expired
    expired
  rescue IntegrationOrganisationChoice::Taken => e
    redirect_to(owner.is_a?(Fund) ? fund_ledger_setting_path(fund_id: owner.id) : investor_path(owner),
                alert: "That #{provider&.organisation_phrase || 'Xero organisation'} is already connected to #{e.owner_name}.")
  end

  private

  # A portfolio company (Xero) or a fund (xero-fund-ledger-sync), always of the signed-in admin's firm
  def owner_of(payload)
    return Fund.find_by!(id: payload["owner_id"], entity_id: current_user.entity_id) if payload["owner_type"] == "Fund"

    Investor.find_by!(id: payload["owner_id"], entity_id: current_user.entity_id)
  end

  def authorize_owner(owner)
    authorize owner, (owner.is_a?(Fund) ? :connect_fund_books? : :send_connect_link?), policy_class: IntegrationConnectionPolicy
  end

  def expired
    skip_authorization
    redirect_to integration_connections_path, alert: IntegrationOauthController::EXPIRED_MESSAGE
  end
end
