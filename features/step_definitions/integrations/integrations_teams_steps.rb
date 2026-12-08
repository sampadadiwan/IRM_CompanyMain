# frozen_string_literal: true

# Microsoft Teams channels (openspec/changes/teams-alerts/business-rules.md). Reused: integrations_webhook_steps.rb
# (the shared Add form, test message, DNS), integrations_events_steps.rb (the call, remittances, Activity entries),
# integrations_simulator_console_steps.rb (faults), webhook_stubs.rb (endpoint stubs).

module IntegrationsTeamsSteps
  TEAMS_URL = "https://prod-00.westeurope.logic.azure.com/workflows/abc123/triggers/manual/paths/invoke?api-version=2016-06-01&sig=S3cr3tSig"

  def create_teams_channel(entity, name:, url: TEAMS_URL, events: [], simulated: false)
    provider = TeamsProvider.new
    grant, = provider.grant_for(name:, url:, simulated:)
    connection = IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: @user)
    connection.update!(subscribed_events: events)
    connection
  end

  def teams_card(request = last_webhook_request)
    body = JSON.parse(request[:body])
    expect(body["type"]).to eq("message")
    attachment = body["attachments"].first
    expect(attachment["contentType"]).to eq("application/vnd.microsoft.card.adaptive")
    attachment["content"]
  end

  def teams_runs(card = teams_card) = card["body"].flat_map { |block| block["inlines"] }
end
World(IntegrationsTeamsSteps)

Given("my entity has a Teams channel {string} subscribed to {string}") do |name, events|
  @webhook_url = IntegrationsTeamsSteps::TEAMS_URL
  @connection = create_teams_channel(integration_entity, name:, events: events.split(",").map(&:strip))
end

Given("my entity has a simulated Teams channel") do
  @connection = create_teams_channel(integration_entity, name: TeamsProvider.new.simulated_connection_name, url: nil, simulated: true)
end

Given("Teams accepts the channel's messages") do
  stub_webhook_endpoint(@webhook_url, { status: 202, body: "" })
end

Given("Teams answers {int}") do |status|
  stub_webhook_endpoint(@webhook_url, { status:, body: '{"error":{"code":"WorkflowNotFound"}}' })
end

Given("Teams answers {int} with Retry-After {int} once, then {int}") do |first, after, second|
  stub_webhook_endpoint(@webhook_url, { status: first, body: "", headers: { "Retry-After" => after.to_s } }, { status: second, body: "" })
end

When("I open the Add Teams channel form") do
  visit new_integration_webhook_path(provider: "teams")
end

When("I reconnect {string}") do |name|
  visit integration_connection_path(connection_named(name))
  within("#integration_reconnect_banner") { click_button "Reconnect" }
end

Then("the page shows the address {string} and not {string}") do |shown, hidden|
  @connection = IntegrationConnection.where(entity_id: integration_entity.id, provider: "teams").order(:id).last
  visit integration_connection_path(@connection)
  expect(find("#integration_webhook_address").text).to eq(shown)
  expect(page.html).not_to include(hidden)
  expect(@connection.settings.to_json).not_to include(hidden)
  expect(@connection.credentials_hash["url"]).to include(hidden)
end

Then("my entity has {int} Teams channel(s)") do |count|
  expect(IntegrationConnection.where(entity_id: integration_entity.id, provider: "teams").count).to eq(count)
end

Then("Teams received the card text {string}") do |text|
  card = teams_card
  expect(teams_runs(card).pluck("text").join).to eq(text)
  expect(card["fallbackText"]).to eq(text)
end

Then("the card has {string} and {string} in bold") do |first, second|
  bold = teams_runs.select { |run| run["weight"] == "Bolder" }.pluck("text")
  expect(bold).to include(first, second)
end

Then("the card's button opens the call in CapHive") do
  action = teams_card["actions"].first
  expect([action["type"], action["title"]]).to eq(["Action.OpenUrl", "Open in CapHive"])
  expect(action["url"]).to end_with("/capital_calls/#{event_call.id}")
end

Then("the card has the literal text run {string}") do |text|
  run = teams_runs.find { |r| r["text"] == text }
  expect(run).to be_present
  expect(run["weight"]).to eq("Bolder")
  expect(teams_card["body"].pluck("type").uniq).to eq(["RichTextBlock"])
end

Then("the simulated channel lists the message {string}") do |text|
  message = @connection.reload.integration_simulated_records.live.of_type("Message").order(:id).last
  expect(message&.fields&.dig("text")).to eq(text)
end

When("I post the Add Teams channel form directly with {string}") do |name|
  rack_browser.post integration_webhooks_path, provider: "teams", name:, url: IntegrationsTeamsSteps::TEAMS_URL
end

When("CapHive support signed in as me adds the Teams channel {string}") do |name|
  @support_session = impersonation_session_for(@user)
  @support_session.post "/integrations/webhooks", params: { provider: "teams", name:, url: IntegrationsTeamsSteps::TEAMS_URL }
  @support_session.follow_redirect! while @support_session.response.redirect?
end

Then("the simulated API log shows the address with {string} and not its signature") do |masked|
  call = @connection.reload.integration_simulated_api_calls.newest_first.first
  secret = Rack::Utils.parse_query(URI.parse(@connection.credentials_hash["url"]).query)["sig"]
  expect(call.url).to include(masked)
  expect(call.url).not_to include(secret)
end
