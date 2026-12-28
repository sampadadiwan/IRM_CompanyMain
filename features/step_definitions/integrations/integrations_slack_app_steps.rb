# frozen_string_literal: true

# The firm's own Slack app (openspec/changes/slack-firm-owned-app). Reused: integrations_steps.rb (set_entity_flag,
# rack_browser, create_slack_connection, "a security event … is recorded", "support is told …"),
# security_auth_b_steps.rb (impersonation_session_for), tenant_isolation_batch1_steps.rb ("I am denied access").

module IntegrationsSlackAppSteps
  CLIENT_ID = "4829301746.7712093384"
  CLIENT_SECRET = "3f9a1c7e5b2d8f6a0c4e9b1d7f3a5c8e"
  SIGNING_SECRET = "8e1f4a7c0d3b6e9f2a5c8d1e4b7a0f3c"

  def firm_slack_app(entity = integration_entity)
    SlackApp.find_by(entity_id: entity.id)
  end

  def save_slack_app_keys(client_id:, client_secret:, signing_secret:)
    visit slack_app_path
    fill_in "slack_app_client_id", with: client_id
    fill_in "slack_app_client_secret", with: client_secret
    fill_in "slack_app_signing_secret", with: signing_secret
    find("#slack_app_save").click
  end

  def manifest_on_page
    YAML.safe_load(Nokogiri::HTML(page.html).at_css("#slack_app_manifest").text)
  end

  def expected_host = ENV.fetch("BASE_URL").chomp("/")

  # The labels of a Slack form's input fields, top to bottom
  def form_labels(view) = Array(view["blocks"]).select { |b| b["type"] == "input" }.map { |b| b.dig("label", "text") }

  # The welcome posted on connect and by Send test message; saving_off_on names the connection when saving from Slack is off
  def slack_welcome(firm, saving_off_on: nil)
    second = if saving_off_on
               "To save Slack messages to CapHive, a company admin first switches it on in CapHive: " \
                 "Settings › Integrations › #{saving_off_on} › Capture. Then type /caphive help"
             else
               "To check saving to CapHive works, type /caphive help"
             end
    "CapHive is connected to this channel. Alerts for #{firm} will appear here.\n#{second}"
  end
end
World(IntegrationsSlackAppSteps)

Given("my firm has saved Slack app details") do
  @slack_app = SlackApp.find_by(entity_id: integration_entity.id) || FactoryBot.build(:slack_app, entity: integration_entity)
  @slack_app.update!(FactoryBot.attributes_for(:slack_app, :with_keys).merge(saved_by: @user))
end

Given("my firm's Slack app is fixed to the workspace {string} {string}") do |team_id, team_name|
  firm_slack_app.update_columns(team_id:, team_name:)
end

Given("Beta Partners has its own Slack app") do
  @beta_app = FactoryBot.create(:slack_app, :with_keys, entity: Entity.find_by!(name: "Beta Partners"))
end

When("I open Your Slack app") do
  visit slack_app_path
end

When("I open Your Slack app with the Host header {string}") do |host|
  rack_browser.get slack_app_path, {}, "HTTP_HOST" => host
  @page_source = rack_browser.last_response.body
end

When("I save the Slack app details {string}, {string}, {string}") do |client_id, client_secret, signing_secret|
  save_slack_app_keys(client_id:, client_secret:, signing_secret:)
end

When("I save valid Slack app details") do
  save_slack_app_keys(client_id: IntegrationsSlackAppSteps::CLIENT_ID, client_secret: IntegrationsSlackAppSteps::CLIENT_SECRET,
                      signing_secret: IntegrationsSlackAppSteps::SIGNING_SECRET)
end

When("I save Client ID {string} with new secrets") do |client_id|
  save_slack_app_keys(client_id:, client_secret: "a1" * 16, signing_secret: "b2" * 16)
end

When("CapHive support signed in as me saves Slack app details") do
  @support_session = impersonation_session_for(@user)
  @support_session.patch "/integrations/slack/app", params: { slack_app: { client_id: IntegrationsSlackAppSteps::CLIENT_ID,
                                                                           client_secret: IntegrationsSlackAppSteps::CLIENT_SECRET,
                                                                           signing_secret: IntegrationsSlackAppSteps::SIGNING_SECRET } }
  @support_session.follow_redirect! while @support_session.response.redirect?
end

When("I patch my Slack app details directly") do
  rack_browser.patch "/integrations/slack/app", slack_app: { client_id: IntegrationsSlackAppSteps::CLIENT_ID,
                                                             client_secret: IntegrationsSlackAppSteps::CLIENT_SECRET,
                                                             signing_secret: IntegrationsSlackAppSteps::SIGNING_SECRET }
  visit rack_browser.last_response.headers["Location"] if rack_browser.last_response.redirect?
end

When("I delete my Slack app directly") do
  rack_browser.delete "/integrations/slack/app"
  visit rack_browser.last_response.headers["Location"] if rack_browser.last_response.redirect?
end

When("I download the Slack app description") do
  rack_browser.get manifest_slack_app_path
  @download = rack_browser.last_response
end

Then("the Create app in Slack link opens Slack's create-app page with the description") do
  href = find("#slack_app_create_link")[:href]
  uri = URI.parse(href)
  expect("#{uri.scheme}://#{uri.host}#{uri.path}").to eq("https://api.slack.com/apps")
  query = Rack::Utils.parse_query(uri.query)
  expect(query["new_app"]).to eq("1")
  @page_manifest = manifest_on_page
  expect(YAML.safe_load(query["manifest_yaml"])).to eq(@page_manifest)
end

Then("the description sends Slack's requests to my firm's address and the sign-in back to CapHive") do
  manifest = manifest_on_page
  address = "#{expected_host}/integrations/inbound/slack/#{firm_slack_app.inbound_token}"
  expect(manifest.dig("settings", "interactivity", "request_url")).to eq(address)
  expect(manifest.dig("settings", "interactivity", "message_menu_options_url")).to eq(address)
  expect(manifest.dig("features", "slash_commands", 0, "url")).to eq(address)
  expect(manifest.dig("features", "slash_commands", 0, "command")).to eq("/caphive")
  expect(manifest.dig("features", "shortcuts", 0, "name")).to eq("Save to CapHive")
  expect(manifest.dig("oauth_config", "redirect_urls")).to eq(["#{expected_host}/integrations/oauth/slack/callback"])
  expect(manifest.dig("oauth_config", "scopes", "bot")).to eq(%w[incoming-webhook commands users:read users:read.email])
  expect(manifest.dig("display_information", "name")).to eq("CapHive")
  @first_token = firm_slack_app.inbound_token
end

Then("the download is the same description, named {string}") do |name|
  expect(@download.headers["Content-Disposition"]).to include(name)
  expect(YAML.safe_load(@download.body)).to eq(@page_manifest)
  expect(@download.body).not_to start_with("---")
end

Then("the description names the same address as before") do
  expect(manifest_on_page.dig("settings", "interactivity", "request_url")).to end_with("/integrations/inbound/slack/#{@first_token}")
  expect(SlackApp.where(entity_id: integration_entity.id).count).to eq(1)
end

Then("the description names the CapHive host, not {string}") do |host|
  html = Nokogiri::HTML(@page_source)
  manifest = YAML.safe_load(html.at_css("#slack_app_manifest").text)
  expect(manifest.dig("settings", "interactivity", "request_url")).to start_with("#{expected_host}/")
  expect(@page_source).not_to include(host)
end

Then("the page source shows the description's {string} as text") do |text|
  expect(@page_source).to include(CGI.escapeHTML(text))
end

Then("the Slack app keys show {string}") do |text|
  expect(find("#slack_app_saved_keys")).to have_text(text)
end

Then("neither Slack secret appears in the page source") do
  [IntegrationsSlackAppSteps::CLIENT_SECRET, IntegrationsSlackAppSteps::SIGNING_SECRET].each do |secret|
    expect(page.html).not_to include(secret)
  end
end

Then("the Slack secrets are stored encrypted") do
  row = SlackApp.connection.select_one("SELECT client_secret, signing_secret FROM slack_apps WHERE id = #{firm_slack_app.id.to_i}")
  expect(row["client_secret"]).not_to include(IntegrationsSlackAppSteps::CLIENT_SECRET)
  expect(row["signing_secret"]).not_to include(IntegrationsSlackAppSteps::SIGNING_SECRET)
  expect(firm_slack_app.signing_secret).to eq(IntegrationsSlackAppSteps::SIGNING_SECRET)
end

Then("my firm has no saved Slack app details") do
  app = firm_slack_app
  expect(app.nil? || !app.keys_saved?).to be true
end

Then("my firm's Slack app has Client ID {string}") do |client_id|
  expect(firm_slack_app.client_id).to eq(client_id)
end

Then("my firm's Slack app secrets are unchanged") do
  app = firm_slack_app
  expect(app.client_secret).to eq(IntegrationsSlackAppSteps::CLIENT_SECRET)
  expect(app.signing_secret).to eq(IntegrationsSlackAppSteps::SIGNING_SECRET)
end

Then("my firm's Slack app has no workspace") do
  expect(firm_slack_app.team_id).to be_nil
end

Then("the field {string} says {string}") do |field, message|
  expect(find_field(field).find(:xpath, "..")).to have_text(message)
end

Then("the Slack card shows {string}") do |text|
  within("#integration_catalogue_slack") { expect(page).to have_text(text) }
end

Then("the Slack card does not show {string}") do |text|
  within("#integration_catalogue_slack") { expect(page).to have_no_text(text) }
end

Then("the Slack card has a {string} button") do |label|
  within("#integration_catalogue_slack") { expect(page).to have_button(label) }
end

Then("the Slack card has a {string} link") do |label|
  within("#integration_catalogue_slack") { expect(page).to have_link(label) }
end

Then("I see my firm's own Slack app address, not Beta Partners'") do
  expect(page.html).to include(firm_slack_app.inbound_token)
  expect(page.html).not_to include(@beta_app.inbound_token)
end

Then("Beta Partners' Slack app is unchanged") do
  expect(@beta_app.reload.client_id).to eq(IntegrationsSlackAppSteps::CLIENT_ID)
end

# ── Connect through the firm's app (phase 2) ──────────────────────────────────────────────────────

Given("my firm has not set up its Slack app") do
  @no_firm_slack_app = true
end

Given("Slack accepts revoke requests for every channel") do
  stub_slack_revoke
end

Given("my entity also has a Slack connection to {string}") do |channel|
  create_slack_connection(integration_entity, channel:)
end

When("Slack returns the workspace {string} {string} for my sign-in") do |team_id, team|
  stub_slack_oauth_access(team_id:, team:)
  finish_slack_sign_in(@state)
end

When("I remove my Slack app") do
  visit slack_app_path
  find("#slack_app_confirm_remove").click
end

Then("the welcome message was posted to Slack for {string}, saying to switch on saving for {string}") do |firm, connection|
  expect(welcome_posts.pluck("text")).to include(slack_welcome(firm, saving_off_on: connection))
end

Then("my firm's Slack app is fixed to the workspace {string}") do |team_id|
  expect(firm_slack_app.team_id).to eq(team_id)
end

Then("the remove confirmation reads {string}") do |text|
  expect(find("#slack_app_remove_text", visible: :all).text(:all).squish).to eq(text)
end

Then("the Slack connections {string} and {string} are disconnected") do |first, second|
  [first, second].each { |name| expect(slack_connection_named(name).status).to eq("disconnected") }
end

Then("Slack was asked to revoke {int} tokens") do |count|
  expect(a_request(:post, "https://slack.com/api/auth.revoke")).to have_been_made.times(count)
end

Then("my firm has no Slack app") do
  expect(firm_slack_app).to be_nil
end

Given("saving from Slack is switched on for {string}") do |name|
  connection = slack_connection_named(name)
  connection.update!(settings: connection.settings_hash.merge("capture_enabled" => true))
end

Then("Slack received the welcome text for {string}") do |firm|
  expect(posted_messages.pluck("text")).to include(slack_welcome(firm))
end

Then("Slack received the welcome text for {string}, saying to switch on saving for {string}") do |firm, connection|
  expect(posted_messages.pluck("text")).to include(slack_welcome(firm, saving_off_on: connection))
end

Then("its simulated channel holds the welcome message for {string}, saying to switch on saving for {string}") do |firm, connection|
  expect(messages_of(@connection).map { |r| r.fields["text"] }).to eq([slack_welcome(firm, saving_off_on: connection)])
end

# ── The firm's address and the Saving check (phase 3) ─────────────────────────────────────────────

module IntegrationsSlackAppSteps
  def firm_slack_command(text, user: "U0RAJ", team: "T0ALPHA", **)
    slack_post({ command: "/caphive", text: text.delete_prefix("/caphive").strip, team_id: team, team_domain: "alpha", user_id: user,
                 channel_id: "C0FUND", channel_name: "fund-ops", trigger_id: "trg.1",
                 response_url: "https://hooks.slack.com/commands/#{team}/1/x" }, **)
  end

  def slack_time(text) = Time.zone.parse(text)
end

Given("I note my firm's Slack app address") do
  @old_token = firm_slack_app.inbound_token
end

Given("my firm's Slack app has been removed") do
  firm_slack_app.remove!(@user)
end

Given("Beta Partners has its own Slack app and a Slack connection in workspace {string} with capture on") do |team|
  beta = Entity.find_by!(name: "Beta Partners")
  @beta_app = FactoryBot.create(:slack_app, :with_keys, entity: beta, signing_secret: "c" * 32, team_id: team, team_name: "Shared")
  @beta_connection = create_slack_connection(beta, channel: "#beta-ops")
  @beta_connection.update!(inbound_account_key: team, connected_at: 30.days.ago, settings: @beta_connection.settings_hash.merge("team_id" => team, "capture_enabled" => true,
                                                                                                                                "granted_scopes" => SlackProvider::SCOPES))
end

Given("Slack verified a request from my firm's app at {string}") do |at|
  firm_slack_app.update_columns(last_verified_at: slack_time(at))
end

When("at {string} Raj types {string}") do |at, text|
  travel_to(slack_time(at)) { firm_slack_command(text) }
end

When("at {string} a Slack command signed with a wrong secret arrives at my firm's address") do |at|
  travel_to(slack_time(at)) { firm_slack_command("help", secret: "f" * 32) }
end

When("a Slack command signed with a wrong secret arrives at my firm's address") do
  firm_slack_command("help", secret: "f" * 32)
end

When("{int} Slack commands signed with a wrong secret arrive at my firm's address within a minute") do |count|
  @burst_start = Time.zone.now.change(sec: 0, usec: 0)
  count.times { |i| travel_to(@burst_start + (i * 0.5).seconds) { firm_slack_command("help", secret: "f" * 32) } }
end

When("{int} Slack commands from my firm's app arrive within {int} seconds, from {string}") do |count, seconds, at|
  start = slack_time(at)
  count.times { |i| travel_to(start + (seconds.to_f * i / count).seconds) { firm_slack_command("help") } }
end

When("Raj types {string} at my firm's old Slack app address") do |text|
  firm_slack_command(text, secret: IntegrationsSlackAppSteps::SIGNING_SECRET, address: @old_token)
end

When("a Slack command signed with Beta Partners' secret arrives at my firm's address") do
  firm_slack_command("help", secret: @beta_app.signing_secret)
end

When("a Slack command arrives at an address that belongs to no firm") do
  firm_slack_command("help", secret: IntegrationsSlackAppSteps::SIGNING_SECRET, address: "Zx9" * 11)
end

When("a Slack command signed with my firm's secret arrives without a firm address") do
  firm_slack_command("help", address: :none)
end

When("a Slack command signed with my firm's secret {int} minutes ago arrives at my firm's address") do |minutes|
  firm_slack_command("help", timestamp: minutes.minutes.ago.to_i)
end

When("Raj types {string} from workspace {string}") do |text, team|
  firm_slack_command(text, team:)
end

Then("the Saving check on Your Slack app reads {string}") do |text|
  visit slack_app_path
  expect(find("#slack_app_saving_check").text.squish).to eq(text)
end

Then("the Saving check on the Capture tab of {string} reads {string}") do |name, text|
  visit capture_tab_integration_connection_path(slack_connection_named(name))
  expect(find("#slack_app_saving_check").text.squish).to eq(text)
end

Then("my firm's Slack app has a failed check at the start of the burst") do
  expect(firm_slack_app.last_failed_at).to eq(@burst_start)
end

Then("my firm's Slack app was last verified at {string}") do |at|
  expect(firm_slack_app.last_verified_at).to eq(slack_time(at))
end

Then("my firm's Slack app has a failed check") do
  expect(firm_slack_app.last_failed_at).to be_present
end

Then("no Slack app has a check time") do
  expect(SlackApp.where.not(last_verified_at: nil).or(SlackApp.where.not(last_failed_at: nil))).to be_none
end

Then("Beta Partners' Slack connection has no capture activity") do
  expect(IntegrationSyncRun.where(kind: "capture", integration_connection_id: @beta_connection.id)).to be_none
end

Then("my firm's Slack app was verified just now") do
  expect(firm_slack_app.last_verified_at).to be_within(5.seconds).of(Time.current)
end

Then("step {int} of {string} passed with the Slack welcome for {string}, saying to switch on saving for {string}, in the vendor column") do |number, key, firm, connection|
  text = "#simulated: #{slack_welcome(firm, saving_off_on: connection)}"
  result = latest_run(key).results[number - 1]
  expect(result).to include("ok" => true, "vendor" => text)
  scenarios_page
  within("#showcase_steps_#{key}") { expect(page).to have_text(text.lines.first.chomp) }
end

# ── Same-firm guard (phase 4) ─────────────────────────────────────────────────────────────────────

Given("Beta Partners has a Slack connection to {string}") do |channel|
  beta = Entity.find_by(name: "Beta Partners") || Entity.create!(name: "Beta Partners", entity_type: "Investment Fund",
                                                                 primary_email: "ops@betapartners.com")
  set_entity_flag(beta, :enable_integrations)
  @connection = create_slack_connection(beta, channel:)
end

Given("a {string} delivery carrying {string}'s event is Queued for that connection") do |event, firm|
  @connection.update_columns(subscribed_events: [event])
  @run = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "event_delivery",
                                    trigger: "event", event_name: event, status: "queued", queued_at: Time.current,
                                    payload: sample_payload(event).merge("entity_id" => Entity.find_by!(name: firm).id))
end

Given("developer alerts are captured") do
  allow(ExceptionNotifier).to receive(:notify_exception)
end

Then("a developer alert names the firm mismatch") do
  expect(ExceptionNotifier).to have_received(:notify_exception).with(
    an_object_having_attributes(message: a_string_including("firm mismatch run=#{@run.id}")), anything
  )
end

Then("{string} is still {string}") do |name, status|
  expect(connection_named(name).status).to eq(status)
end

Given("for Slack capture, {}") do |change|
  case change.strip
  when "nothing changed" then nil
  when "capture is switched off" then step %(capture is switched off for "Slack · #fund-ops")
  when "the connection needs attention" then step %("Slack · #fund-ops" is "needs_reconnect")
  when "the firm's integrations are off" then step "the entity has integrations switched off"
  else raise ArgumentError, "unknown capture change: #{change}"
  end
end

# ── The form shows only the chosen kind's fields ──────────────────────────────────────────────────

Given("Slack updates forms") do
  stub_request(:post, "https://slack.com/api/views.update").to_return do |request|
    (@updated_views ||= []) << JSON.parse(request.body)
    { status: 200, headers: { "Content-Type" => "application/json" }, body: { ok: true, view: { id: "V1" } }.to_json }
  end
end

Given("Slack refuses form updates from an older copy") do
  stub_request(:post, "https://slack.com/api/views.update").to_return do |request|
    (@updated_views ||= []) << JSON.parse(request.body)
    { status: 200, headers: { "Content-Type" => "application/json" }, body: { ok: false, error: "hash_conflict" }.to_json }
  end
end

Given("{string} saves only {string} from Slack") do |name, kinds|
  connection = slack_connection_named(name)
  connection.update!(settings: connection.settings_hash.merge("capture_kinds" => kinds.split(",").map(&:strip)))
end

When("Raj switches the form's Save as to {string}") do |kind|
  view = last_view.merge("id" => "V1", "hash" => "1712.abc")
  slack_interaction({ type: "block_actions", team: { id: "T0ALPHA" }, user: { id: "U0RAJ" }, view:,
                      actions: [{ type: "static_select", action_id: "kind", block_id: "kind", selected_option: { value: kind } }] })
end

When("a kind change arrives for a form CapHive did not open") do
  slack_interaction({ type: "block_actions", team: { id: "T0ALPHA" }, user: { id: "U0RAJ" },
                      view: { id: "V9", hash: "1712.abc", callback_id: "another_apps_form", blocks: [] },
                      actions: [{ type: "static_select", action_id: "kind", block_id: "kind", selected_option: { value: "task" } }] })
end

Then("the form opened with the fields {string}") do |labels|
  expect(form_labels(last_view)).to eq(labels.split(",").map(&:strip))
end

Then("Slack was asked to update the form to the fields {string}") do |labels|
  update = @updated_views.to_a.last || raise("Slack was not asked to update the form")
  expect(update).to include("view_id" => "V1", "hash" => "1712.abc")
  expect(form_labels(update["view"])).to eq(labels.split(",").map(&:strip))
end

Then("the updated form has {string} chosen as Save as and the text {string}") do |label, text|
  blocks = @updated_views.last.dig("view", "blocks")
  expect(blocks.find { |b| b["block_id"] == "kind" }.dig("element", "initial_option", "text", "text")).to eq(label)
  expect(blocks.find { |b| b["block_id"] == "text" }.dig("element", "initial_value")).to eq(text)
end

Then("Slack was not asked to update the form") do
  expect(a_request(:post, "https://slack.com/api/views.update")).not_to have_been_made
end

Then("CapHive answered Slack with nothing to show") do
  expect(@inbound_response.status).to eq(200)
  expect(inbound_json).to eq({})
end

Then("Your Slack app says saving from Slack is off for {string}, linking to its Capture tab") do |name|
  connection = slack_connection_named(name)
  within("#slack_app_connections") do
    expect(page).to have_text("#{name} (Connected) · saving from Slack is off: switch it on")
    expect(find("#slack_app_capture_#{connection.id}")[:href]).to eq(integration_connection_path(connection, tab: "capture"))
  end
end

Then("Your Slack app says saving from Slack is on for {string}") do |name|
  within("#slack_app_connections") { expect(page).to have_text("#{name} (Connected) · saving from Slack is on") }
  expect(page).to have_no_css("#slack_app_capture_off")
end
