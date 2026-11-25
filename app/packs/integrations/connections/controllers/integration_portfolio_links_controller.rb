# Connect links in bulk (openspec/changes/integration-portfolio-scale § 2, H4–H6, E4–E6, X3–X5): the firm's portfolio
# companies for one company-owned connector, their connection and link status, and links sent to many at once.
class IntegrationPortfolioLinksController < ApplicationController
  after_action :verify_authorized

  # GET /integrations/portfolio?provider=xero&status=…
  def index
    authorize IntegrationConnection, :connections?
    skip_policy_scope # rows are the signed-in firm's own portfolio companies (IntegrationPortfolioLinks.rows)
    load_page
  end

  # POST /integrations/portfolio — selected[] investor ids with emails[investor_id]
  def create
    authorize IntegrationConnection, :send_bulk_links? # never while support is signed in as the admin (connect?)

    simulated = simulated?
    return redirect_to(integration_portfolio_links_path(provider: provider.key), alert: IntegrationProviders.not_enabled_message(provider)) unless simulated || (IntegrationProviders.connectable?(provider) && IntegrationProviders.enabled?(current_user.entity, provider))

    emails = Array(params[:selected]).to_h { |id| [id.to_i, params.dig(:emails, id.to_s).to_s.strip] }
    return redirect_to(integration_portfolio_links_path(provider: provider.key), alert: "Choose at least one company.") if emails.empty?

    result = IntegrationPortfolioLinks.send_links!(entity: current_user.entity, provider:, user: current_user, emails:, simulated:)
    redirect_to integration_portfolio_links_path(provider: provider.key), **flash_for(result)
  end

  private

  def provider
    @provider ||= IntegrationPortfolioLinks.providers.find { |p| p.key == params[:provider].to_s } || IntegrationPortfolioLinks.providers.first ||
                  raise(ActiveRecord::RecordNotFound)
  end

  def simulated?
    params[:simulated] == "1" && provider.simulatable? && IntegrationSimulatorPolicy.new(current_user, current_user.entity).simulate?
  end

  def load_page
    @providers = IntegrationPortfolioLinks.providers
    rows = IntegrationPortfolioLinks.rows(current_user.entity, provider.key)
    @counts = IntegrationPortfolioLinks.counts(rows)
    @status = params[:status].presence_in(IntegrationPortfolioLinks::STATUSES.keys)
    @rows = @status ? rows.select { |row| row.status == @status } : rows
    @enabled = IntegrationProviders.enabled?(current_user.entity, provider)
    @real = IntegrationProviders.connectable?(provider) && @enabled
    @can_simulate = provider.simulatable? && IntegrationSimulatorPolicy.new(current_user, current_user.entity).simulate?
    @can_send = policy(IntegrationConnection).send_bulk_links? && current_user.support_user_id.blank?
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path, "#{provider.label} · portfolio companies" => nil }
  end

  def flash_for(result)
    parts = ["#{result[:sent]} #{result[:sent] == 1 ? 'link' : 'links'} sent"]
    parts << "already connected: #{result[:skipped].to_sentence}" if result[:skipped].any?
    parts << "no valid email for #{result[:invalid].to_sentence}" if result[:invalid].any?
    message = "#{parts.join('; ')}."
    result[:sent].positive? ? { notice: message } : { alert: message }
  end
end
