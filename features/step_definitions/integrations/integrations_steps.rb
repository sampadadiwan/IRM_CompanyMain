# frozen_string_literal: true

# Integration connections — phase 1 (openspec/changes/integration-connections/business-rules.md § 1, 2, 6, 7).
# Reused: login.rb ("Im logged in as a user …"), common.rb ("the user has role …", "I should see …"),
# tenant_isolation_batch1_steps.rb ("I am denied access"), security_auth_b_steps.rb (impersonation_session_for).

module IntegrationsSteps
  def integration_entity
    @user.entity.reload
  end

  def set_entity_flag(entity, flag, on: true)
    entity.permissions.public_send(on ? :set : :unset, flag)
    Entity.where(id: entity.id).update_all(permissions: entity.read_attribute(:permissions))
    # integration-entitlements — a firm with Integrations on gets every connector unless a scenario says otherwise
    Entity.where(id: entity.id).update_all(enabled_integrations: (1 << Entity.enabled_integrations.keys.size) - 1) if flag == :enable_integrations && on
  end

  def slack_connection_named(name)
    IntegrationConnection.find_by!(name:)
  end

  # A connection row as a sign-in would create it, without going through Slack
  def create_slack_connection(entity, channel:, status: "connected", user: nil, events: [], simulated: false)
    IntegrationConnection.create!(
      entity:, owner: entity, provider: "slack", name: "Slack · #{channel}", status:,
      external_account_id: "T0ALPHA/C#{channel.delete('#').upcase}", external_account_name: entity.name,
      credentials: { "access_token" => "xoxb-existing", "webhook_url" => "https://hooks.slack.com/services/x" }.to_json,
      settings: { "channel" => channel, "granted_scopes" => %w[incoming-webhook] }.merge(simulated ? { "simulated" => true } : {}),
      subscribed_events: events, connected_by: user, connected_at: 1.day.ago
    )
  end

  def rack_browser
    page.driver.browser
  end

  # Starts sign-in the way the Connect button does and returns the state Slack would echo back
  def start_slack_sign_in(connection: nil)
    ensure_firm_slack_app(integration_entity)
    path = "/integrations/slack/connect"
    path += "?connection_id=#{connection.id}" if connection
    rack_browser.post(path)
    @last_start_response = rack_browser.last_response
    location = @last_start_response.headers["Location"].to_s
    Rack::Utils.parse_query(URI(location).query.to_s)["state"]
  end

  def finish_slack_sign_in(state, params = { code: "c1" })
    visit "/integrations/oauth/slack/callback?#{URI.encode_www_form(params.merge(state:))}"
  end

  def alerts_for(connection, kind)
    Noticed::Event.where(type: "IntegrationConnectionNotifier", record: connection)
                  .select { |event| event.params[:kind].to_s == kind || event.params["kind"].to_s == kind }
  end
end
World(IntegrationsSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("the entity has integrations switched on") do
  set_entity_flag(integration_entity, :enable_integrations)
end

Given("the entity has {string} switched on") do |flag|
  set_entity_flag(integration_entity, flag.to_sym)
end

# slack-firm-owned-app — no region has Slack keys any more; each firm brings its own app
Given("Slack is not configured for this region") do
  expect(Rails.application.credentials.dig(:integrations, :slack)).to be_nil
end

Given("my entity has a Slack connection to {string}") do |channel|
  @connection = create_slack_connection(integration_entity, channel:, user: @user)
end

Given("my entity has a Slack connection to {string} that is {string}") do |channel, status|
  @connection = create_slack_connection(integration_entity, channel:, user: @user, status:)
end

Given("the connection is subscribed to {string} and has {int} activity entries") do |events, count|
  @connection.update_columns(subscribed_events: events.split(",").map(&:strip))
  count.times do |i|
    IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "test_message",
                               trigger: "manual", status: "succeeded", queued_at: (i + 1).hours.ago)
  end
end

Given("there is another company admin {string} in my entity") do |first_name|
  @other_admin = FactoryBot.create(:user, entity: integration_entity, first_name:)
  @other_admin.add_role :company_admin
end

# ── Integrations page ─────────────────────────────────────────────────────────────────────────────

When("I open the Integrations page") do
  visit integration_connections_path
end

When("I open the connection {string}") do |name|
  visit integration_connection_path(slack_connection_named(name))
end

Then("I see the {string} system with a Connect button") do |key|
  within("#integration_catalogue_#{key}") { expect(page).to have_button("Connect") }
end

Then("I see the {string} system as not set up in this region") do |key|
  within("#integration_catalogue_#{key}") do
    expect(page).to have_text("Not set up in this region")
    expect(page).to have_no_button("Connect")
  end
end

When("I click {string} on the {string} card") do |label, key|
  within("#integration_catalogue_#{key}") { click_on label }
end

Then("I see the systems {string} as coming soon") do |keys|
  keys.split(",").map(&:strip).each do |key|
    within("#integration_catalogue_#{key}") do
      expect(page).to have_text("Coming soon")
      expect(page).to have_no_button("Connect")
    end
  end
end

# ── Sign-in ───────────────────────────────────────────────────────────────────────────────────────

When("I connect Slack and Slack grants channel {string}") do |channel|
  stub_slack_oauth_access(channel:, channel_id: "C#{channel.delete('#').upcase}")
  state = start_slack_sign_in
  finish_slack_sign_in(state)
end

When("I start connecting Slack") do
  @state = start_slack_sign_in
end

When("Slack returns {string} for my sign-in") do |error|
  finish_slack_sign_in(@state, { error: })
end

When("I return from Slack {int} minutes later") do |minutes|
  stub_slack_oauth_access
  travel(minutes.minutes) { finish_slack_sign_in(@state) }
end

When("I return from Slack") do
  stub_slack_oauth_access
  finish_slack_sign_in(@state)
end

When("I open the same Slack return link again") do
  finish_slack_sign_in(@state)
end

When("I return from Slack with a sign-in started by {string}") do |_first_name|
  # A state issued to the other admin, in their own session
  other_session = {}
  @state = IntegrationOauthState.issue(session: other_session, user: @other_admin, provider_key: "slack")
  stub_slack_oauth_access
  finish_slack_sign_in(@state)
end

When("Slack rejects the sign-in code with {string}") do |error|
  stub_slack_oauth_access(error:)
  finish_slack_sign_in(@state)
end

When("I reconnect it and Slack grants token {string}") do |token|
  stub_slack_oauth_access(token:)
  state = start_slack_sign_in(connection: @connection)
  finish_slack_sign_in(state)
end

Then("no request was made to Slack's token endpoint") do
  expect(a_request(:post, "https://slack.com/api/oauth.v2.access")).not_to have_been_made
end

Then("the connection {string} is {string}") do |name, status|
  expect(slack_connection_named(name).status).to eq(status)
end

Then("my entity has {int} Slack connection(s)") do |count|
  expect(IntegrationConnection.where(entity_id: integration_entity.id, provider: "slack").not_disconnected.count).to eq(count)
end

Then("the connection {string} shows workspace {string} and was connected by me") do |name, workspace|
  connection = slack_connection_named(name)
  expect(connection.external_account_name).to eq(workspace)
  expect(connection.connected_by_id).to eq(@user.id)
end

Then("a security event {string} is recorded") do |kind|
  expect(SecurityEvent.where(kind:).count).to be >= 1
end

Then("the same connection is connected with token {string}, {int} subscribed events and {int} activity entries") do |token, events, runs|
  connection = IntegrationConnection.find(@connection.id)
  expect(connection.status).to eq("connected")
  expect(connection.credentials_hash["access_token"]).to eq(token)
  expect(connection.subscribed_events_list.size).to eq(events)
  expect(connection.integration_sync_runs.count).to eq(runs)
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

When("I pause the connection") do
  visit integration_connection_path(@connection)
  within("##{ActionView::RecordIdentifier.dom_id(@connection, :header)}") { click_button "Pause" }
end

When("I resume the connection") do
  visit integration_connection_path(@connection)
  within("##{ActionView::RecordIdentifier.dom_id(@connection, :header)}") { click_button "Resume" }
end

When("I disconnect the connection") do
  visit integration_connection_path(@connection)
  click_button "confirm_disconnect_#{@connection.id}"
end

Then("no request was made to Slack") do
  expect(a_request(:any, /slack\.com/)).not_to have_been_made
end

Then("Slack was asked to revoke token {string}") do |token|
  expect(a_request(:post, "https://slack.com/api/auth.revoke").with(headers: { "Authorization" => "Bearer #{token}" })).to have_been_made
end

Then("the connection's stored access is deleted and it has {int} activity entries") do |runs|
  connection = IntegrationConnection.find(@connection.id)
  expect(connection.status).to eq("disconnected")
  expect(connection.credentials).to be_nil
  expect(connection.integration_sync_runs.count).to eq(runs)
end

# ── Health ────────────────────────────────────────────────────────────────────────────────────────

When("Slack refuses CapHive's access {int} time(s) with {string}") do |times, reason|
  times.times { @connection.reload.mark_needs_reconnect!(reason) }
end

When("the connection's first failure was {int} hours ago and the 24-hour check runs twice") do |hours|
  @connection.update_columns(first_failed_at: hours.hours.ago)
  2.times { @connection.reload.mark_sync_failing! }
end

When("the connection succeeds again") do
  @connection.reload.record_success!
end

Then("{string} and {string} each get {int} {string} alert(s)") do |first, second, count, kind|
  events = alerts_for(@connection, kind)
  expect(events.size).to eq(count)
  [first, second].each do |name|
    user = User.find_by!(first_name: name, entity_id: @connection.entity_id)
    expect(Noticed::Notification.where(event_id: events.map(&:id), recipient: user).count).to eq(count)
  end
end

Then("no integration alert is sent") do
  expect(Noticed::Event.where(type: "IntegrationConnectionNotifier", record: @connection)).to be_none
end

Then("the alert reads {string}") do |text|
  event = Noticed::Event.where(type: "IntegrationConnectionNotifier", record: @connection).last
  expect(event.notifications.first.message).to eq(text)
end

# ── Owners ────────────────────────────────────────────────────────────────────────────────────────

Then("a Slack connection owned by the fund {string} is refused") do |fund_name|
  fund = Fund.find_by!(name: fund_name)
  connection = IntegrationConnection.new(entity_id: fund.entity_id, owner: fund, provider: "slack", name: "Slack · #x",
                                         connected_at: Time.current)
  expect(connection).not_to be_valid
  expect(connection.errors[:owner]).to include("is not supported by this system")
end

Then("a connection for my entity owned by the fund {string} is refused") do |fund_name|
  fund = Fund.find_by!(name: fund_name)
  connection = IntegrationConnection.new(entity: integration_entity, owner: fund, provider: "slack", name: "Slack · #x",
                                         connected_at: Time.current)
  expect(connection).not_to be_valid
  expect(connection.errors[:owner]).to include("must belong to the same firm")
end

# ── Access (features/security/integrations_access.feature) ────────────────────────────────────────

When("I post to {string}") do |path|
  rack_browser.post(path.gsub(":id", @connection&.id.to_s))
  @last_status = rack_browser.last_response.status
  visit rack_browser.last_response.headers["Location"] if rack_browser.last_response.redirect?
end

# "the response is not found" — security_funds_medium_steps.rb (page.status_code)

Given("the other tenant {string} has a Slack connection to {string}") do |tenant, channel|
  entity = Entity.find_by!(name: tenant)
  set_entity_flag(entity, :enable_integrations)
  @connection = create_slack_connection(entity, channel:)
end

Then("the other tenant's connection is still {string}") do |status|
  expect(@connection.reload.status).to eq(status)
end

When("CapHive support signed in as me tries to connect Slack") do
  @support_session = impersonation_session_for(@user)
  @support_session.post "/integrations/slack/connect"
  @support_session.follow_redirect! while @support_session.response.redirect?
end

When("CapHive support signed in as me pauses the connection") do
  @support_session = impersonation_session_for(@user)
  @support_session.post "/integration_connections/#{@connection.id}/pause"
end

Then("support is told {string}") do |text|
  expect(@support_session.response.body).to include(CGI.escapeHTML(text))
end

Then("no sign-in was started") do
  expect(a_request(:any, /slack\.com/)).not_to have_been_made
end

# ── Built-in data feeds ───────────────────────────────────────────────────────────────────────────

Given("Market Data settings select FX provider {string} and price providers {string}") do |fx, prices|
  MarketDataSetting.find_or_initialize_by(entity_id: integration_entity.id, fund_id: nil)
                   .update!(fx_feed_enabled: fx.present?, fx_providers: fx.split(",").map(&:strip),
                            price_feed_enabled: prices.present?, price_providers: prices.split(",").map(&:strip))
end

Given("the {string} {string} feed ran on {string} with status {string}, {int} loaded and {int} missing") do |provider, kind, date, status, loaded, missing|
  MarketDataRun.create!(entity: @feed_entity || integration_entity, kind:, provider:, run_date: Date.parse(date), status:,
                        loaded_count: loaded, missing: Array.new(missing) { |i| { "key" => "K#{i}", "reason" => "not found" } },
                        error_message: status == "failed" ? "HTTP 500 for https://example.test/secret-path" : nil)
end

Given("for tenant {string} the {string} {string} feed ran on {string} with status {string}") do |tenant, provider, kind, date, status|
  entity = Entity.find_by!(name: tenant)
  MarketDataRun.create!(entity:, kind:, provider:, run_date: Date.parse(date), status:, loaded_count: 0)
end

Then("the feed {string} shows {string}") do |label, text|
  row = find("#integration_built_in_feeds tr", text: label)
  expect(row).to have_text(text)
end

Then("there is no feed {string}") do |label|
  expect(page).to have_no_css("#integration_built_in_feeds tr", text: label)
end

Then("the page shows no systems or connections") do
  expect(page).to have_no_css("#integration_catalogue")
  expect(page).to have_no_text("No connections yet")
end

Then("the need-attention count is {int}") do |count|
  card = find("#integration_stats .card-body", text: "Need attention")
  expect(card.find("h2").text.strip).to eq(count.to_s)
end

Then("the page does not show {string}") do |text|
  expect(page).to have_no_text(text)
end

# ── Simulators ────────────────────────────────────────────────────────────────────────────────────

When("staff simulate a {string} connection for my entity with execute {string}") do |provider, execute|
  @sim_out = StringIO.new
  @sim_result = IntegrationSimulation.new(execute: execute == "on", out: @sim_out).connect(provider, integration_entity.id)
end

When("staff simulate a {string} connection for entity id {int}") do |provider, entity_id|
  @sim_out = StringIO.new
  @sim_error = nil
  begin
    IntegrationSimulation.new(execute: true, out: @sim_out).connect(provider, entity_id)
  rescue IntegrationSimulation::Error => e
    @sim_error = e.message
  end
end

When("staff simulate a {string} connection for my entity, expecting an error") do |provider|
  @sim_out = StringIO.new
  begin
    IntegrationSimulation.new(execute: true, out: @sim_out).connect(provider, integration_entity.id)
  rescue IntegrationSimulation::Error => e
    @sim_error = e.message
  end
end

When("staff simulate a refusal for that connection") do
  @connection = @sim_result.connection
  IntegrationSimulation.new(execute: true, out: StringIO.new).fail(@connection.id, "refused")
end

When("I reconnect the simulated connection") do
  visit integration_connection_path(@connection)
  click_button "Reconnect", match: :first
  # Simulated sign-in: CapHive's copy of Slack's permission page (integration-simulated-systems D4)
  click_button "simulated_consent_allow"
end

Then("the simulation output says {string}") do |text|
  expect(@sim_out.string).to include(text)
end

Then("the simulation stopped with {string}") do |text|
  expect(@sim_error).to eq(text)
end

Then("my entity has no integration connections") do
  expect(IntegrationConnection.where(entity_id: integration_entity.id)).to be_none
end

Then("a simulated connection {string} is connected and badged Simulated") do |name|
  @connection = IntegrationConnection.find_by!(name:)
  expect(@connection.status).to eq("connected")
  expect(@connection.simulated?).to be(true)
  visit integration_connections_path
  within("##{ActionView::RecordIdentifier.dom_id(@connection)}") { expect(page).to have_text("Simulated") }
end

# E46 — every connector has a mock vendor API with loadable record rules, and a full simulated
# connect + disconnect through it sends nothing to the network (integration-simulated-systems)
Then("every connectable connector has a simulator that makes no requests") do
  make_portfolio_company(integration_entity, "Simulated Portco") # connectors owned by a portfolio company (Xero)
  # connectors owned by a ledger fund (xero_ledger): a fund with its ledger on
  entity = integration_entity
  entity.permissions.set(:enable_fund_ledger)
  Entity.where(id: entity.id).update_all(permissions: entity.read_attribute(:permissions))
  ledger_fund = Fund.create!(entity:, name: "Simulated Ledger Fund", currency: "INR", unit_types: "A", category: "Category II",
                             start_date: Date.new(2026, 1, 1), first_close_date: Date.new(2026, 1, 1), details: "E46")
  FundLedgerSetting.create!(entity_id: entity.id, fund_id: ledger_fund.id, go_live_date: Date.new(2026, 4, 1)).update_columns(enabled: true)
  # connectors owned by a USD fund (plaid-bank-feed)
  Fund.create!(entity:, name: "Simulated USD Fund", currency: "USD", unit_types: "A", category: "Category II",
               start_date: Date.new(2026, 1, 1), first_close_date: Date.new(2026, 1, 1), details: "E46")
  IntegrationProviders.registry.each_key do |key|
    provider = IntegrationProviders.fetch(key)
    expect(provider.simulatable?).to be(true), "#{key} has no mock vendor API"
    expect(IntegrationSimulatorSchema.for(key).record_types).not_to be_empty
    connection = IntegrationSimulation.new(execute: true, out: StringIO.new).connect(key, integration_entity.id).connection
    expect(connection.simulated?).to be(true)
    connection.disconnect!(nil)
  end
  expect(a_request(:any, //)).not_to have_been_made
end

# ── Small helpers used by the features above ──────────────────────────────────────────────────────

Given("Slack accepts revoke requests") do
  stub_slack_revoke
end

Given("Slack answers revoke requests with status {int}") do |status|
  stub_slack_revoke(status:)
end

Given("I am not a company admin") do
  @user.remove_role :company_admin
  @user.add_role :employee unless @user.has_role?(:employee)
end

When("I visit the other tenant's connection page") do
  visit integration_connection_path(@connection)
end

Then("there are {int} Slack connections named {string}, one disconnected") do |count, name|
  rows = IntegrationConnection.where(entity_id: integration_entity.id, name:)
  expect(rows.count).to eq(count)
  expect(rows.where(status: "disconnected").count).to eq(1)
end

# Integrations page tabs: Available systems first and open by default; each tab has an icon and a count
Then('the Integrations tabs are {string} with {string} open') do |labels, open|
  tabs = all("#integration_index_tabs nav a.nav-link")
  expect(tabs.map { |t| t.text.sub(/\s*\d+\z/, "").strip }).to eq(labels.split(", "))
  tabs.each { |t| expect(t).to have_css("i.ti") }
  expect(find("#integration_index_tabs nav a.nav-link.active").text).to start_with(open)
end
