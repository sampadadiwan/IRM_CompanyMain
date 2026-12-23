# Settings › Integrations: the connections table, the built-in data feeds, the systems that can be
# connected, and the connection page with pause / resume / disconnect.
# openspec/changes/integration-connections — design card ⑧. Worked examples H1, H4, H5, H19,
# E39–E43, X3–X5.
class IntegrationConnectionsController < ApplicationController
  include IntegrationStreamAlerts

  ACTIVITY_PAGE = 25

  REPLAY_DAYS = 92

  before_action :set_connection, only: %i[show update pause resume destroy test_message activity events investor_details capture capture_tab sync_now send_all reconcile correct_edits retry_run retry_failed replay push_tab push_enable push_disable]
  after_action :verify_authorized
  after_action :verify_policy_scoped, only: :index

  def index
    authorize IntegrationConnection
    policy = policy(IntegrationConnection)
    @show_connections = policy.connections?
    # :owner — the "Belongs to" column; without it each row loads its owner (N+1 review fix)
    # integration-usability H4 — connections that need attention first, then by system and name
    @connections = policy_scope(IntegrationConnection).includes(:connected_by, :owner).order(:provider, :name).to_a
                                                      .sort_by.with_index { |c, i| [c.needs_attention? ? 0 : 1, i] }
    @providers = @show_connections ? IntegrationProviders.all : []
    # E41 — market-data-only firms see only this section
    @feeds = IntegrationBuiltInFeeds.for(current_user.entity)
    @bread_crumbs = { Settings: nil, Integrations: nil }
  end

  # POST /integration_connections/request_enable?provider=teams — integration-entitlements H2, E3: emails CapHive
  # support once a week at most per connector; the card then shows who asked and when
  def request_enable
    authorize IntegrationConnection, :request_enable?
    provider = IntegrationProviders.fetch(params[:provider])
    entity = current_user.entity
    return redirect_to(integration_connections_path, notice: "#{provider.label} is already enabled.") if IntegrationProviders.enabled?(entity, provider)

    if (asked = IntegrationEnableRequests.recent(entity, provider.key))
      return redirect_to(integration_connections_path, notice: "#{provider.label} was already requested on #{l(asked[:at].to_date)}.")
    end

    IntegrationEnableRequests.record!(entity, provider, current_user)
    redirect_to integration_connections_path, notice: "Request sent. CapHive will let you know when #{provider.label} is enabled."
  rescue IntegrationProviders::Unknown
    head :not_found
  end

  def show
    # Someone with only their own connection comes from their profile; the Integrations page isn't theirs
    @bread_crumbs = if policy(IntegrationConnection).index?
                      { Settings: nil, Integrations: integration_connections_path, @connection.name => nil }
                    else
                      { 'My profile': user_path(current_user), @connection.name => nil }
                    end
  end

  # POST …/sync_now — salesforce-connector E3: one pass now (queued; Activity shows it)
  def sync_now
    IntegrationPassJob.perform_later(@connection.id, "manual", current_user.id)
    respond_with_connection("Sync started. Activity shows the result.")
  end

  # POST …/send_all — salesforce-connector H11: one delivery of every matched record (the M1 delivery job,
  # so retries and Activity are the same as for events)
  def send_all
    force = params[:force] == "1"
    IntegrationSendAll.call(@connection, current_user, force:)
    respond_with_connection(force ? "Resending every record's figures. Activity shows the result." : "Sending all figures. Activity shows the result.")
  end

  # GET …/activity — H7: 25 entries a page, newest first (lazy tab frame); integration-usability H3: a result filter
  def activity
    render_activity
  end

  # POST …/retry_run — integration-usability H1: one failed delivery sent again (a new entry, the same event)
  def retry_run
    run = @connection.integration_sync_runs.find(params[:run_id])
    return render_activity(message: "That entry can't be retried.", level: :alert) unless run.retryable?

    IntegrationDeliveryJob.perform_later(IntegrationSyncRun.retry!(run, current_user).id)
    render_activity(message: "Sending #{run.display_event} again. The new entry is at the top.")
  end

  # POST …/retry_failed — integration-usability H2: every retryable failed delivery of the last 7 days (≤ 100)
  def retry_failed
    runs = IntegrationSyncRun.retryable_for(@connection)
    runs.each { |run| IntegrationDeliveryJob.perform_later(IntegrationSyncRun.retry!(run, current_user).id) }
    render_activity(message: if runs.any?
                               "Sending #{runs.size} failed #{runs.size == 1 ? 'delivery' : 'deliveries'} again."
                             else
                               "Nothing to retry."
                             end,
                    level: runs.any? ? :notice : :alert)
  end

  # GET …/events — H13 (lazy tab frame)
  def events
    render partial: "integration_connections/events", locals: { connection: @connection }
  end

  # PATCH — salesforce-two-way-sync E3: whether edits made in the other system are put right (recorded)
  def correct_edits
    on = params[:correct_edits] == "1"
    @connection.update!(settings: @connection.settings_hash.merge("correct_edits" => on))
    redirect_to integration_connection_path(@connection),
                notice: on ? "Edits made in #{@connection.provider_label} will be put right on each sync" : "Edits made in #{@connection.provider_label} will only be counted"
  end

  # xero-fund-ledger-sync H5 — per month and mapped account: CapHive's figure, the other system's, the difference
  def reconcile
    report = XeroLedgerReconcile.new(@connection).call
    render partial: "integration_connections/reconcile", locals: { connection: @connection, report:, error: nil }
  rescue IntegrationProvider::Error => e
    render partial: "integration_connections/reconcile", locals: { connection: @connection, report: nil, error: e.plain || e.message }
  end

  # PATCH — H13: the events this connection receives. E29 — only events the connector supports.
  def update
    wanted = Array(params.dig(:integration_connection, :subscribed_events)).map(&:to_s)
    settings = @connection.settings_hash
    if @connection.connector.fund_filter? && params.dig(:integration_connection, :fund_scope).present?
      # webhook-out-v2 H1, X1 — only this firm's funds; "chosen" with none is refused
      ids = if params.dig(:integration_connection, :fund_scope) == "chosen"
              Fund.where(entity_id: @connection.entity_id, id: Array(params.dig(:integration_connection, :fund_ids)).map(&:to_i)).pluck(:id)
            else
              []
            end
      return respond_with_events("Choose at least one fund, or All funds.", level: :alert) if ids.empty? && params.dig(:integration_connection, :fund_scope) == "chosen"

      settings = settings.merge("fund_ids" => ids)
    end
    @connection.update!(subscribed_events: @connection.connector.supported_events & wanted, settings:)
    respond_with_events("Events saved")
  end

  # POST …/replay — webhook-out-v2 H2, E1, E2, X2: every event delivered or failed between two dates (≤ 92 days, ≤ 500
  # events) is sent again as a new entry, each event once, keeping its delivery id
  def replay
    from = parse_date(params[:from])
    to = parse_date(params[:to])
    error = if from.nil? || to.nil? then "Give both dates."
            elsif from > to then "The start date is after the end date."
            elsif (to - from).to_i > REPLAY_DAYS then "Replay at most #{REPLAY_DAYS} days at a time."
            end
    return render_activity(message: error, level: :alert) if error

    runs = IntegrationSyncRun.replayable_for(@connection, from.beginning_of_day..to.end_of_day)
    runs.each { |run| IntegrationDeliveryJob.perform_later(IntegrationSyncRun.retry!(run, current_user, replay: true).id) }
    render_activity(message: if runs.any?
                               "Replaying #{runs.size} #{runs.size == 1 ? 'event' : 'events'} from #{l(from)} to #{l(to)}."
                             else
                               "No events between #{l(from)} and #{l(to)}."
                             end,
                    level: runs.any? ? :notice : :alert)
  end

  # PATCH …/investor_details — D14, E36, E37, X17: confirmed in a modal; recorded as a security event
  def investor_details
    on = ActiveModel::Type::Boolean.new.cast(params[:include_investor_details]) == true
    return respond_with_events("Investor details can't be switched on while CapHive support is signed in as you.", level: :alert) if on && !policy(@connection).configure_investor_details?

    channel = connected_to
    settings = @connection.settings_hash.merge("include_investor_details" => on,
                                               "investor_details_changed_by" => current_user.full_name,
                                               "investor_details_changed_at" => Time.current.iso8601)
    @connection.update!(settings:)
    SecurityEvents.record(on ? "integration.investor_details_on" : "integration.investor_details_off",
                          user: current_user, entity_id: @connection.entity_id,
                          details: { "system" => @connection.provider_label, "account" => @connection.name })
    respond_with_events(on ? "Investor names and amounts will be included in #{channel}" : "Investor names and amounts will no longer be included in #{channel}")
  end

  # GET …/capture_tab (lazy tab frame)
  def capture_tab
    render partial: "integration_connections/capture", locals: { connection: @connection, conn_policy: policy(@connection) }
  end

  # PATCH …/capture — slack-capture H4, E9, X13: the switch and which record types; recorded
  def capture
    unless policy(@connection).configure_capture?
      return respond_with_capture("Reconnect #{@connection.provider_label} to allow saving messages into CapHive.", level: :alert,
                                                                                                                    status: :unprocessable_content)
    end

    wanted = params.fetch(:integration_connection, {})
    on = ActiveModel::Type::Boolean.new.cast(wanted[:capture_enabled]) == true
    kinds = IntegrationCaptureKinds.keys & Array(wanted[:capture_kinds]).map(&:to_s)
    was_on = @connection.capture_enabled?
    @connection.update!(settings: @connection.settings_hash.merge("capture_enabled" => on, "capture_kinds" => kinds.presence || IntegrationCaptureKinds.keys))
    if on != was_on
      SecurityEvents.record(on ? "integration.capture_on" : "integration.capture_off", user: current_user, entity_id: @connection.entity_id,
                                                                                       details: { "system" => @connection.provider_label, "account" => @connection.name })
    end
    firm = @connection.entity.name
    message = on ? "People in #{firm}'s #{@connection.provider_label} can now save messages to CapHive." : "Saving from #{@connection.provider_label} is switched off."
    respond_with_capture(message)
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

  ACTIVITY_FILTERS = %w[failed succeeded skipped].freeze

  # GET …/push_tab — integration-instant-sync H1 (lazy tab frame; the token once, after Turn on / New token)
  def push_tab
    render_push
  end

  # POST …/push_enable — H1, E4: a new token (the old one stops working), shown once
  def push_enable
    token = IntegrationPush.enable!(@connection, current_user)
    WebhookSecretReveal.hold!(@connection, current_user, token, kind: "push_token")
    render_push(message: "Instant sync is on. Copy the token now: it won't be shown again.")
  end

  # DELETE …/push_disable — H3
  def push_disable
    IntegrationPush.disable!(@connection)
    render_push(message: "Instant sync is off. Pushes are refused; the hourly sync carries on.")
  end

  private

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue ArgumentError
    nil
  end

  def render_push(message: nil)
    token = WebhookSecretReveal.take!(@connection, current_user, kind: "push_token")
    render partial: "integration_connections/push", locals: { connection: @connection.reload, token:, message:, conn_policy: policy(@connection) }
  end

  def render_activity(message: nil, level: :notice)
    filter = params[:result].presence_in(ACTIVITY_FILTERS)
    runs = @connection.integration_sync_runs.newest_first
    runs = runs.where(status: filter) if filter
    page = [params[:page].to_i, 1].max
    locals = { connection: @connection, page:, filter:, message:, level:, conn_policy: policy(@connection),
               runs: runs.offset((page - 1) * ACTIVITY_PAGE).limit(ACTIVITY_PAGE).to_a, more: runs.offset(page * ACTIVITY_PAGE).exists?,
               retryable_count: policy(@connection).retry_failed? ? IntegrationSyncRun.retryable_for(@connection).size : 0 }
    render partial: "integration_connections/activity", locals:
  end

  # X5 — another firm's connection is not found through the scope
  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:id])
    authorize @connection
  end

  def connected_to = helpers.integration_connected_to(@connection)

  def deliver_test_message(run)
    label = @connection.provider_label
    @connection.connector.test_run(@connection, run)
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

  def respond_with_events(message, level: :notice)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace("integration_connection_events", partial: "integration_connections/events",
                                                                             locals: { connection: @connection.reload }), message, level)
      end
      format.html { redirect_to integration_connection_path(@connection, tab: "events"), level => message }
    end
  end

  def respond_with_capture(message, level: :notice, status: :ok)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace("integration_connection_capture", partial: "integration_connections/capture",
                                                                              locals: { connection: @connection.reload, conn_policy: policy(@connection) }),
                       message, level, status:)
      end
      format.html { redirect_to integration_connection_path(@connection, tab: "capture"), level => message }
    end
  end

  def fail_run(run, message)
    run.update!(status: "failed", error_message: message, finished_at: Time.current)
  end

  def respond_with_connection(message, level: :notice)
    respond_to do |format|
      format.turbo_stream do
        render_streams([
                         turbo_stream.replace(helpers.dom_id(@connection), partial: "integration_connections/connection",
                                                                           locals: { connection: @connection }),
                         turbo_stream.replace(helpers.dom_id(@connection, :header), partial: "integration_connections/header",
                                                                                    locals: { connection: @connection }),
                         # Stats cards on the index equal the table's rows by health (Screen standards)
                         turbo_stream.replace("integration_stats", partial: "integration_connections/stats",
                                                                   locals: { connections: policy_scope(IntegrationConnection).to_a,
                                                                             feeds: IntegrationBuiltInFeeds.for(current_user.entity) })
                       ], message, level)
      end
      format.html { redirect_to integration_connection_path(@connection), level => message }
    end
  end
end
