# About one integration (openspec/changes/integration-entitlements D4, H4): what it does, how it connects, whether
# it is enabled for the firm, and the firm's connections of it — like a support agent's page. Listed whether or not
# the integration is enabled, so people know it is there and can ask for it.
class IntegrationSystemsController < ApplicationController
  after_action :verify_authorized

  rescue_from IntegrationProviders::Unknown do
    skip_authorization
    head :not_found
  end

  # GET /integrations/systems/:key
  def show
    authorize IntegrationConnection, :connections?
    @provider = IntegrationProviders.fetch(params[:key])
    entity = current_user.entity
    @enabled = IntegrationProviders.enabled?(entity, @provider)
    @asked = IntegrationEnableRequests.recent(entity, @provider.key)
    @connections = policy_scope(IntegrationConnection).where(provider: @provider.key).not_disconnected.includes(:owner).order(:name).limit(50).to_a
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path, @provider.label => nil }
  end
end
