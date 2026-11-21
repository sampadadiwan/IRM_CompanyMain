# The organisation step after an admin's sign-in that lists several (xero-connector card ②, H3 admin half).
# Only the admin who signed in may choose; the held grant is used once.
class IntegrationOrganisationChoicesController < ApplicationController
  after_action :verify_authorized

  def show
    @payload = IntegrationOrganisationChoice.fetch(params[:id])
    return expired unless @payload && @payload["user_id"] == current_user.id

    @owner = Investor.find_by!(id: @payload["owner_id"], entity_id: current_user.entity_id)
    authorize @owner, :send_connect_link?, policy_class: IntegrationConnectionPolicy
    @tenants = Array(@payload.dig("grant", "settings", "tenants"))
    @action = integration_organisation_choice_path(params[:id])
    render "integration_connect_links/choose"
  end

  def create
    payload = IntegrationOrganisationChoice.fetch(params[:id])
    return expired unless payload && payload["user_id"] == current_user.id

    owner = Investor.find_by!(id: payload["owner_id"], entity_id: current_user.entity_id)
    authorize owner, :send_connect_link?, policy_class: IntegrationConnectionPolicy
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
    redirect_to investor_path(owner), alert: "That Xero organisation is already connected to #{e.owner_name}."
  end

  private

  def expired
    skip_authorization
    redirect_to integration_connections_path, alert: IntegrationOauthController::EXPIRED_MESSAGE
  end
end
