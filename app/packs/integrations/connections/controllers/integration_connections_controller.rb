# Settings › Integrations: the connections table, the built-in data feeds, the systems that can be
# connected, and the connection page with pause / resume / disconnect.
# openspec/changes/integration-connections — design card ⑧. Worked examples H1, H4, H5, H19,
# E39–E43, X3–X5.
class IntegrationConnectionsController < ApplicationController
  before_action :set_connection, only: %i[show pause resume destroy]
  after_action :verify_authorized
  after_action :verify_policy_scoped, only: :index

  def index
    authorize IntegrationConnection
    policy = policy(IntegrationConnection)
    @show_connections = policy.connections?
    # :owner — the "Belongs to" column; without it each row loads its owner (N+1 review fix)
    @connections = policy_scope(IntegrationConnection).includes(:connected_by, :owner).order(:provider, :name).to_a
    @providers = @show_connections ? IntegrationProviders.all : []
    # E41 — market-data-only firms see only this section
    @feeds = IntegrationBuiltInFeeds.for(current_user.entity)
    @bread_crumbs = { Settings: nil, Integrations: nil }
  end

  def show
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path, @connection.name => nil }
  end

  # H4 — Happy path: pause stops everything at once
  def pause
    @connection.pause!(current_user)
    respond_with_connection("#{@connection.provider_label} (#{connected_to}) paused")
  end

  def resume
    @connection.resume!(current_user)
    respond_with_connection("#{@connection.provider_label} (#{connected_to}) resumed")
  end

  # H5 — Happy path: revoke, wipe the grant, keep history
  def destroy
    @connection.disconnect!(current_user)
    respond_with_connection("#{@connection.provider_label} (#{connected_to}) disconnected. Its activity history is kept.")
  end

  private

  # X5 — another firm's connection is not found through the scope
  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:id])
    authorize @connection
  end

  def connected_to
    @connection.settings_hash["channel"].presence || @connection.external_account_name.presence || @connection.name
  end

  def respond_with_connection(message)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:notice] = message
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@connection), partial: "integration_connections/connection",
                                                            locals: { connection: @connection }),
          turbo_stream.replace(helpers.dom_id(@connection, :header), partial: "integration_connections/header",
                                                                     locals: { connection: @connection }),
          # Stats cards on the index equal the table's rows by health (Screen standards)
          turbo_stream.replace("integration_stats", partial: "integration_connections/stats",
                                                    locals: { connections: policy_scope(IntegrationConnection).to_a,
                                                              feeds: IntegrationBuiltInFeeds.for(current_user.entity) })
        ]
      end
      format.html { redirect_to integration_connection_path(@connection), notice: message }
    end
  end
end
