# Settings › Integrations: the connections table, the built-in data feeds, the systems that can be
# connected, and the connection page with pause / resume / disconnect.
# openspec/changes/integration-connections — design card ⑧. Worked examples H1, H4, H5, H19,
# E39–E43, X3–X5.
class IntegrationConnectionsController < ApplicationController
  before_action :set_connection, only: %i[show pause resume destroy test_message]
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

  # Send test message (integration-simulated-systems H2; integration-connections H17, X15): the
  # connector's own client posts through the connection's webhook — the vendor, or its mock for a
  # simulated connection. One Activity entry records the outcome.
  def test_message
    run = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection,
                                     kind: "test_message", trigger: "manual", status: "running", created_by: current_user,
                                     queued_at: Time.current, started_at: Time.current, attempts: 1)
    message = deliver_test_message(run)
    respond_with_connection(message, level: run.reload.status == "succeeded" ? :notice : :alert)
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

  def deliver_test_message(run)
    label = @connection.provider_label
    @connection.connector.test_message(@connection)
    run.update!(status: "succeeded", finished_at: Time.current)
    @connection.record_success!
    "Test message sent"
  rescue IntegrationProvider::Refused
    # X15 / X7 — access refused: Needs reconnecting, one alert
    fail_run(run, "#{label} refused CapHive's access")
    @connection.mark_needs_reconnect!("#{label} refused the test message")
    "#{label} refused the message: CapHive's access was removed. Reconnect to fix this."
  rescue IntegrationProvider::Transient
    fail_run(run, "#{label} was unavailable")
    @connection.record_failure!("#{label} was unavailable")
    "#{label} was unavailable. Try again shortly."
  rescue IntegrationProvider::Rejected
    # X2 / X5 — the vendor rejected what we sent; the connection itself is fine
    fail_run(run, "#{label} rejected the message")
    "#{label} rejected the message"
  end

  def fail_run(run, message)
    run.update!(status: "failed", error_message: message, finished_at: Time.current)
  end

  def respond_with_connection(message, level: :notice)
    respond_to do |format|
      format.turbo_stream do
        flash.now[level] = message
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
      format.html { redirect_to integration_connection_path(@connection), level => message }
    end
  end
end
