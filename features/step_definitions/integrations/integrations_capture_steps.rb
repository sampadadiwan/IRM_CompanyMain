# frozen_string_literal: true

# Capture into CapHive (openspec/changes/slack-capture/business-rules.md). Reused: integrations_steps.rb
# (create_slack_connection, rack_browser, set_entity_flag, stub_slack_oauth_access, start/finish sign-in),
# integrations_events_steps.rb (connection_named, "… has no activity", "… is subscribed to …"),
# required_two_factor_sign_in.rb (integration_sign_in), common.rb.

module IntegrationsCaptureSteps
  SLACK_USERS = {
    "U0MEERA" => ["Meera Shah", "meera@alphacap.com"], "U0RAJ" => ["Raj Iyer", "raj@alphacap.com"],
    "U0DEV" => ["Dev Rao", "dev@alphacap.com"], "U0BO" => ["Bo Lee", "bo@betapartners.com"],
    "U0SAM" => ["Sam", "sam@contractor.io"], "U0ASHA" => ["Asha Menon", "asha@alphacap.example"]
  }.freeze
  MESSAGE_TS = "1732086000.123456"

  def capture_user(first_name) = User.find_by!(first_name:)
  def capture_investor(name) = Investor.find_by!(investor_name: name)

  def make_investor(entity, name)
    email = "inv+#{Digest::MD5.hexdigest("#{entity.id}#{name}").first(8)}@example.com"
    investor_entity = Entity.create!(name:, entity_type: "Investor", primary_email: email)
    entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email, city: "Mumbai")
  end

  def make_user(entity, first, last, email, active: true, role: :employee)
    user = FactoryBot.create(:user, entity:, first_name: first, last_name: last, email:)
    user.add_role(role)
    user.update_columns(active: false) unless active
    user
  end

  # ── Test messenger requests ──
  def messenger_post(body, timestamp: Time.current.to_i, signature: nil)
    raw = body.to_json
    rack_browser.post "/integrations/inbound/test_messenger", raw,
                      "CONTENT_TYPE" => "application/json", "HTTP_X_TEST_TIMESTAMP" => timestamp.to_s,
                      "HTTP_X_TEST_SIGNATURE" => signature || TestMessengerProvider.sign(raw, timestamp)
    @inbound_response = rack_browser.last_response
  end

  def capture_body(user, owner: nil, text: "hello", kind: "note", source: nil, workspace: "T0ALPHA", on: nil, owner_id: nil)
    { workspace:, user:, action: "save", kind:, owner_id: owner_id || (owner && capture_investor(owner).id), text:, on:, source:,
      place: "#fund-ops", poster: "Asha Menon" }.compact
  end

  def inbound_json = JSON.parse(@inbound_response.body)

  # ── Slack requests ──
  # slack-firm-owned-app — a real Slack request comes to the firm's own address, signed with its own app's
  # secret (address: :none for the address without a firm part; or another firm's token)
  def slack_post(params, secret: nil, timestamp: Time.current.to_i, address: :firm)
    app = SlackApp.find_by(entity_id: integration_entity.id)
    path = if address == :none
             "/integrations/inbound/slack"
           else
             "/integrations/inbound/slack/#{address == :firm ? app.inbound_token : address}"
           end
    secret ||= app.signing_secret
    body = URI.encode_www_form(params)
    slack_sender.post path, body,
                      "CONTENT_TYPE" => "application/x-www-form-urlencoded", "HTTP_X_SLACK_REQUEST_TIMESTAMP" => timestamp.to_s,
                      "HTTP_X_SLACK_SIGNATURE" => SlackInboundSigning.sign(body, timestamp, secret:)
    @inbound_response = slack_sender.last_response
  end

  # Slack carries no CapHive cookies: its requests never share the signed-in browser's session
  def slack_sender = @slack_sender ||= Rack::Test::Session.new(Capybara.app)

  def slack_interaction(payload) = slack_post({ payload: payload.to_json })

  def slack_command(user_id, text)
    slack_post({ command: "/caphive", text: text.delete_prefix("/caphive").strip, team_id: "T0ALPHA", team_domain: "alpha",
                 user_id:, channel_id: "C0FUND", channel_name: "fund-ops", trigger_id: "trg.1",
                 response_url: "https://hooks.slack.com/commands/T0ALPHA/1/x" })
  end

  def shortcut_payload(user_id, text, files: 0)
    { type: "message_action", callback_id: "save_to_caphive", trigger_id: "trg.2", team: { id: "T0ALPHA", domain: "alpha" },
      user: { id: user_id }, channel: { id: "C0FUND", name: "fund-ops" }, response_url: "https://hooks.slack.com/actions/T0ALPHA/1/x",
      message: { type: "message", ts: MESSAGE_TS, user: "U0ASHA", text:, files: Array.new(files) { |i| { id: "F#{i}" } } } }
  end

  def submission_payload(user_id, kind:, owner:, text:, on: Time.zone.today.iso8601, assignee: nil)
    meta = { source: "C0FUND/#{MESSAGE_TS}", context: { place: "#fund-ops", poster: "Asha Menon",
                                                        permalink: "https://alpha.slack.com/archives/C0FUND/p1732086000123456" } }
    values = { "kind" => { "kind" => { "selected_option" => { "value" => kind } } },
               "owner" => { "owner" => { "selected_option" => { "value" => capture_investor(owner).id.to_s } } },
               "on" => { "on" => { "selected_date" => on } }, "text" => { "text" => { "value" => text } },
               "assignee" => { "assignee" => { "selected_user" => assignee } } }
    { type: "view_submission", team: { id: "T0ALPHA" }, user: { id: user_id },
      view: { id: "V1", callback_id: "caphive_capture", private_metadata: meta.to_json, state: { values: } } }
  end

  def opened_views = @opened_views ||= []
  def last_view = opened_views.last || raise("no form was opened")

  def view_block(id) = last_view["blocks"].find { |b| b["block_id"] == id }
  def view_text = last_view["blocks"].map { |b| b.dig("text", "text") || Array(b["elements"]).pluck("text").join(" ") }.join(" ")

  def capture_runs = IntegrationSyncRun.where(kind: "capture")

  def notes_on(name) = Note.where(owner: capture_investor(name))

  def next_date(token)
    date = Date.parse(token)
    date < Time.zone.today ? date.next_year : date
  end
end
World(IntegrationsCaptureSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("the capture people are set up") do
  entity = integration_entity
  @raj = make_user(entity, "Raj", "Iyer", "raj@alphacap.com")
  make_user(entity, "Dev", "Rao", "dev@alphacap.com", active: false)
  rhea = make_investor(entity, "Rhea Family Trust")
  rhea_llp = make_investor(entity, "Rhea Capital LLP")
  make_investor(entity, "Nadia Holdings")
  [rhea, rhea_llp].each { |inv| AccessRight.create!(owner: inv, user: @raj, entity:, access_type: "Investor") }
  beta = Entity.create!(name: "Beta Partners", entity_type: "Investment Fund", primary_email: "ops@betapartners.com")
  set_entity_flag(beta, :enable_integrations)
  make_user(beta, "Bo", "Lee", "bo@betapartners.com")
  make_investor(beta, "Orion Pension")
  IntegrationProviders.register_for_test!("test_messenger", TestMessengerProvider)
  TestMessengerProvider.emails = IntegrationsCaptureSteps::SLACK_USERS.transform_values(&:last)
end

def create_messenger_connection(entity, name:, workspace:, connected_at:)
  IntegrationConnection.create!(entity:, owner: entity, provider: "test_messenger", name:, status: "connected",
                                inbound_account_key: workspace, credentials: "{}", connected_at:,
                                settings: { "workspace" => workspace, "granted_scopes" => ["capture"], "capture_enabled" => true,
                                            "channel" => "#fund-ops" }, subscribed_events: [])
end

Given("my entity has a Test messenger connection to workspace {string} with capture on") do |workspace|
  @connection = create_messenger_connection(integration_entity, name: "Test messenger · ops", workspace:, connected_at: 20.days.ago)
end

Given("my entity also has a newer Test messenger connection {string} to workspace {string} with capture on") do |name, workspace|
  create_messenger_connection(integration_entity, name:, workspace:, connected_at: 10.days.ago)
end

Given("Beta Partners also has a Test messenger connection to workspace {string} with capture on") do |workspace|
  create_messenger_connection(Entity.find_by!(name: "Beta Partners"), name: "Test messenger · beta", workspace:, connected_at: 5.days.ago)
end

Given("capture is switched off for {string}") do |name|
  connection = connection_named(name)
  connection.update!(settings: connection.settings_hash.merge("capture_enabled" => false))
end

Given("{string} has not granted capture permissions") do |name|
  connection = connection_named(name)
  connection.update!(settings: connection.settings_hash.merge("granted_scopes" => []))
end

Given("{string} is {string}") do |name, status|
  connection_named(name).update_columns(status:)
end

Given("the match for {string} was made {int} hours ago") do |external_id, hours|
  IntegrationRecordLink.where(external_type: "User", external_id:).update_all(last_synced_at: hours.hours.ago)
end

Given("{string}'s email now resolves to {string}") do |external_id, email|
  TestMessengerProvider.emails = TestMessengerProvider.emails.merge(external_id => email)
end

Given("workspace {string} has sent {int} capture requests this minute") do |workspace, count|
  key = "integrations:inbound:test_messenger:#{workspace}:#{Time.current.to_i / 60}"
  Sidekiq.redis { |redis| redis.call("SET", key, count.to_s, "EX", 120) }
end

# ── Test messenger requests ───────────────────────────────────────────────────────────────────────

When(/^"([^"]*)" captures? an? "?(\w+)"? on "([^"]*)" with text "([^"]*)"(?: from message "([^"]*)")?(?: dated "([^"]*)")?(?: from workspace "([^"]*)")?$/) do |user, kind, owner, text, source, on, workspace|
  messenger_post(capture_body(user, owner:, text: text.gsub('\n', "\n"), kind:, source:, on:, workspace: workspace || "T0ALPHA"))
end

Given(/^"([^"]*)" captured a note on "([^"]*)" with text "([^"]*)" from message "([^"]*)"$/) do |user, owner, text, source|
  messenger_post(capture_body(user, owner:, text:, source:))
  expect(inbound_json["type"]).to eq("saved")
end

When("{string} captures a note on {string} with a text of {int} characters") do |user, owner, length|
  messenger_post(capture_body(user, owner:, text: "x" * length))
end

When("{string} captures a note on investor id of {string} with text {string}") do |user, owner, text|
  messenger_post(capture_body(user, owner_id: capture_investor(owner).id, text:))
end

When("{string} searches for {string}") do |user, query|
  messenger_post({ workspace: "T0ALPHA", user:, action: "search", query: })
end

When("{string} sends a capture with a wrong signature") do |user|
  messenger_post(capture_body(user, owner: "Rhea Family Trust"), signature: "bad")
end

When("{string} sends a capture signed {int} minutes ago") do |user, minutes|
  messenger_post(capture_body(user, owner: "Rhea Family Trust"), timestamp: minutes.minutes.ago.to_i)
end

Then("the sender is told {string}") do |text|
  expect(inbound_json["message"].to_s).to include(text)
end

Then("the options are exactly {string}") do |names|
  expect(inbound_json["options"].map(&:last)).to eq(names.split(",").map(&:strip))
end

Then("the options do not include {string}") do |name|
  expect(inbound_json["options"].map(&:last)).not_to include(name)
  expect(inbound_json["options"].size).to be <= 20
end

Then("the sender's email was looked up {int} time(s)") do |count|
  expect(TestMessengerProvider.lookups).to eq(count)
end

Then("there is no match for {string}") do |external_id|
  expect(IntegrationRecordLink.where(external_type: "User", external_id:)).to be_none
end

Then("the inbound answer is {int}") do |status|
  expect(@inbound_response.status).to eq(status)
end

Then("no connection has capture activity") do
  expect(capture_runs).to be_none
end

# ── Notes ─────────────────────────────────────────────────────────────────────────────────────────

Then("{string} has {int} note(s) by {string} tagged {string} saying {string}") do |owner, count, first_name, tag, text|
  notes = notes_on(owner).to_a
  expect(notes.size).to eq(count)
  note = notes.last
  @note = note
  expect(note.user).to eq(capture_user(first_name))
  expect(note.tags).to eq(tag)
  expect(note.details.to_plain_text).to include(text)
end

Then("{string} has no notes") do |owner|
  expect(notes_on(owner)).to be_none
end

Then("that note's source line reads {string}") do |line|
  expect(@note.details.to_plain_text).to include(line)
end

Then("the message {string} is matched to that note") do |source|
  link = IntegrationRecordLink.find_by!(external_type: "Message:note", external_id: source)
  expect(link.local).to eq(@note)
end

Then("the connection's Activity shows {string}") do |text|
  expect(@connection.reload.integration_sync_runs.where(kind: "capture").pluck(:error_message)).to include(text)
end

Then("the connection's Activity shows {string} with {string}") do |result, detail|
  run = @connection.integration_sync_runs.where(kind: "capture").last
  expect(run.display_status).to eq(result)
  expect(run.error_message).to eq(detail)
end

Given("Meera edits that note's text to {string}") do |text|
  @note = notes_on("Rhea Family Trust").last
  @note.update!(details: "<p>#{text}</p>")
end

Then("that note says {string}") do |text|
  expect(@note.reload.details.to_plain_text).to eq(text)
end

Then("that note is dated {string}") do |date|
  expect(notes_on("Rhea Family Trust").last.on).to eq(Date.parse(date))
end

When("I open that note's investor page") do
  visit investor_path(capture_investor("Rhea Family Trust"), tab: "notes")
  @note = notes_on("Rhea Family Trust").last
end

Then("the page shows {string} as text") do |text|
  # the escaped text renders as characters, never as markup
  expect(@note.details.body.to_html).to include(ERB::Util.html_escape(text))
  expect(@note.details.body.to_html).not_to include("<script>")
end

Then("no note was created in either firm") do
  expect(Note.where(tags: "test messenger")).to be_none
end

# ── Capture tab ───────────────────────────────────────────────────────────────────────────────────

When("I open the Capture tab of {string}") do |name|
  visit capture_tab_integration_connection_path(connection_named(name))
end

When("I switch capture on for {string}") do |name|
  visit capture_tab_integration_connection_path(connection_named(name))
  check "integration_capture_enabled"
  click_button "integration_capture_save"
end

When("I post the capture switch on for {string} directly") do |name|
  rack_browser.patch capture_integration_connection_path(connection_named(name)), integration_connection: { capture_enabled: "1" }
end

Then("capture is on for {string}") do |name|
  expect(connection_named(name).capture_enabled?).to be(true)
end

Then("capture is off for {string}") do |name|
  expect(connection_named(name).capture_enabled?).to be(false)
end

When("Raj signs in and posts the capture switch on for {string}") do |name|
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, @raj)
  session.patch capture_integration_connection_path(connection_named(name)), params: { integration_connection: { capture_enabled: "1" } }
end

# ── Slack ─────────────────────────────────────────────────────────────────────────────────────────

Given("my entity has a Slack connection to {string} in workspace {string} with capture on") do |channel, team|
  # slack-firm-owned-app — made through the firm's own app, fixed to that workspace
  ensure_firm_slack_app(integration_entity).update_columns(team_id: team, team_name: integration_entity.name)
  @connection = create_slack_connection(integration_entity, channel:)
  @connection.update!(inbound_account_key: team,
                      settings: @connection.settings_hash.merge("team_id" => team, "capture_enabled" => true,
                                                                "granted_scopes" => SlackProvider::SCOPES))
end

Given("Slack knows the workspace's users") do
  IntegrationsCaptureSteps::SLACK_USERS.each do |id, (name, email)|
    stub_request(:get, "https://slack.com/api/users.info").with(query: { user: id })
                                                          .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                                                                     body: { ok: true, user: { id:, name: name.downcase, real_name: name,
                                                                                               profile: { email:, real_name: name } } }.to_json)
  end
end

Given("Slack opens forms") do
  stub_request(:post, "https://slack.com/api/views.open").to_return do |request|
    opened_views << JSON.parse(request.body)["view"]
    { status: 200, headers: { "Content-Type" => "application/json" }, body: { ok: true, view: { id: "V1" } }.to_json }
  end
  stub_request(:post, %r{\Ahttps://hooks\.slack\.com/(actions|commands)/}).to_return do |request|
    (@response_url_posts ||= []) << JSON.parse(request.body)
    { status: 200, body: "ok" }
  end
end

Given("the Slack connection was granted {string} only") do |scopes|
  @connection.update!(settings: @connection.settings_hash.merge("granted_scopes" => scopes.split(",")))
end

When("Raj uses Save to CapHive on Asha's message {string}") do |text|
  slack_interaction(shortcut_payload("U0RAJ", text))
end

When("Raj uses Save to CapHive on Asha's message {string} with {int} files") do |text, files|
  slack_interaction(shortcut_payload("U0RAJ", text, files:))
end

When(/^Raj submit(?:s|ted) the form for Asha's message with investor "([^"]*)" and text "([^"]*)"$/) do |owner, text|
  slack_interaction(submission_payload("U0RAJ", kind: "note", owner:, text:))
end

When("Meera submits the form as a {string} for Asha's message with investor {string}, text {string}, date {string} and assignee {string}") do |kind, owner, text, on, assignee|
  slack_interaction(submission_payload("U0MEERA", kind:, owner:, text:, on:, assignee:))
end

When("Raj types {string}") do |text|
  slack_command("U0RAJ", text)
end

When("Meera types {string}") do |text|
  slack_command("U0MEERA", text)
end

When("Sam types {string}") do |text|
  slack_command("U0SAM", text)
end

When("a Slack command is signed with a wrong secret") do
  slack_post({ command: "/caphive", text: "help", team_id: "T0SLACK", user_id: "U0RAJ" }, secret: "wrong-secret")
end

When("Meera reconnects Slack and Slack grants {string}") do |scopes|
  stub_request(:post, "https://slack.com/api/oauth.v2.access").to_return(
    status: 200, headers: { "Content-Type" => "application/json" },
    body: { ok: true, access_token: "xoxb-new", scope: scopes, team: { id: "T0ALPHA", name: "Alpha Capital" },
            incoming_webhook: { channel: "#fund-ops", channel_id: "C0FUND", url: "https://hooks.slack.com/services/T0ALPHA/B01/xyz" } }.to_json
  )
  stub_slack_welcome("T0ALPHA")
  @connection.update_columns(status: "needs_reconnect")
  state = start_slack_sign_in(connection: @connection)
  finish_slack_sign_in(state)
end

Then("Slack was asked to open a form with an investor search, today's date and the text {string}") do |text|
  expect(view_block("owner").dig("element", "type")).to eq("external_select")
  expect(view_block("on").dig("element", "initial_date")).to eq(Time.zone.today.iso8601)
  expect(view_block("text").dig("element", "initial_value")).to eq(text)
end

Then("Slack was asked to open a form with the text {string}") do |text|
  expect(view_block("text").dig("element", "initial_value")).to eq(text)
end

Then("Slack was asked to open a form with the investors {string} and the text {string}") do |names, text|
  options = view_block("owner").dig("element", "options").map { |o| o.dig("text", "text") }
  expect(options).to eq(names.split(",").map(&:strip))
  expect(view_block("text").dig("element", "initial_value")).to eq(text)
end

Then("the form says {string}") do |text|
  expect(view_text).to include(text)
end

Then("the form has {string} chosen") do |name|
  expect(view_block("owner").dig("element", "initial_option", "text", "text")).to eq(name)
end

Then("the form's investor hint is {string}") do |hint|
  expect(view_block("owner").dig("hint", "text")).to eq(hint)
end

Then("the form is updated to {string}") do |text|
  body = inbound_json
  expect(body["response_action"]).to eq("update")
  expect(body.dig("view", "blocks", 0, "text", "text")).to include(text)
end

Then("the form links {string}") do |label|
  expect(inbound_json.dig("view", "blocks", 0, "text", "text")).to match(/<https?:[^|]+\|#{Regexp.escape(label)}>/)
end

Then(/^(?:Raj|Sam|Meera) is told privately "([^"]*)"$/) do |text|
  body = inbound_json
  messages = [body["text"]] + Array(@response_url_posts).pluck("text")
  expect(messages.compact.join("\n")).to include(text)
end

Then("Raj's private reply links {string}") do |label|
  expect(inbound_json["text"]).to match(/<https?:[^|]+\|#{Regexp.escape(label)}>/)
end

# ── Tasks and events ──────────────────────────────────────────────────────────────────────────────

Then("{string} has a task {string} assigned to {string} due on the next {string}") do |owner, text, first_name, day|
  task = Task.where(owner: capture_investor(owner)).last
  expect(task.details.to_plain_text).to include(text)
  expect(task.assigned_to).to eq(capture_user(first_name))
  expect(task.due_date).to eq(next_date(day))
end

Then("{string} has a task {string} assigned to {string} due on {string}") do |owner, text, first_name, day|
  task = Task.where(owner: capture_investor(owner)).last
  expect(task.details.to_plain_text).to include(text)
  expect(task.assigned_to).to eq(capture_user(first_name))
  expect(task.due_date).to eq(Date.parse(day))
end

Then("{string} has a task {string} assigned to {string} with no due date") do |owner, text, first_name|
  task = Task.where(owner: capture_investor(owner)).last
  expect(task.details.to_plain_text).to include(text)
  expect(task.assigned_to).to eq(capture_user(first_name))
  expect(task.due_date).to be_nil
end

Then("{string} has an event {string} from {string} to {string} on the next {string}") do |owner, title, from, to, day|
  event = Event.where(owner: capture_investor(owner)).last
  expect(event.title).to eq(title)
  expect(event.start_time.to_date).to eq(next_date(day))
  expect(event.start_time.strftime("%H:%M")).to eq(from)
  expect(event.end_time.strftime("%H:%M")).to eq(to)
  expect(event.source).to eq("slack")
end

Then("{string} has an all-day event {string} on the next {string}") do |owner, title, day|
  event = Event.where(owner: capture_investor(owner)).last
  expect(event.title).to eq(title)
  expect(event.all_day).to be(true)
  expect(event.start_time.to_date).to eq(next_date(day))
end

Then("{string} has no tasks") do |owner|
  expect(Task.where(owner: capture_investor(owner))).to be_none
end

Then("{string} has no events") do |owner|
  expect(Event.where(owner: capture_investor(owner))).to be_none
end
