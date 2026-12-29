# frozen_string_literal: true

# Simulated systems, phase 1 (openspec/changes/integration-simulated-systems/business-rules.md § 1).
# Reused: integrations_steps.rb (entity flags, Slack connections, rack_browser, "the connection … is …",
# "my entity has … Slack connections"), common.rb ("I should see …").

module IntegrationsSimulatedSystemsSteps
  SLACK_DOC_SECRET = "8f742231b10e8888abcd99yyyzzz85a5"
  SLACK_DOC_TIMESTAMP = "1531420618"
  SLACK_DOC_BODY = "token=xyzz0WbapA4vBCDEFasx0q6G&team_id=T1DC2JH3J&team_domain=testteamnow&channel_id=G8PSS9T3V&" \
                   "channel_name=foobar&user_id=U2CERLKJA&user_name=roadrunner&command=%2Fwebhook-collect&text=&" \
                   "response_url=https%3A%2F%2Fhooks.slack.com%2Fcommands%2FT1DC2JH3J%2F397700885554%2F96rGlfmibIGlgcZRskXaIFfN&" \
                   "trigger_id=398738663015.47445629121.803a0bc887a14d10d2c447fce8b6703c"
  SLACK_DOC_SIGNATURE = "v0=a2114d57b48eac39b9ad189dd8316235a7b4a8d21a10bd27519666489c69b503"

  def simulate_slack_connection
    IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @user).connect("slack", integration_entity.id).connection
  end

  def messages_of(connection)
    connection.integration_simulated_records.live.of_type("Message")
  end

  def follow_rack_redirects
    while rack_browser.last_response.redirect?
      location = rack_browser.last_response.headers["Location"]
      rack_browser.get(location)
    end
  end
end
World(IntegrationsSimulatedSystemsSteps)

Given("my entity has a simulated Slack connection") do
  @connection = simulate_slack_connection
end

Given("my entity has {int} simulated Slack connections") do |count|
  @sim_connections = Array.new(count) { simulate_slack_connection }
  @connection = @sim_connections.first
end

When("I start a simulated Slack connection") do
  rack_browser.post "/integrations/slack/connect", simulated: "1"
  visit rack_browser.last_response.headers["Location"]
end

Then("I see the simulated Slack permission page without a password field") do
  expect(page).to have_css("#simulated_consent_ribbon", text: "Simulated")
  expect(page).to have_text("CapHive is requesting permission")
  expect(page).to have_no_css("input[type=password]")
end

When("I allow it for channel {string}") do |channel|
  select channel, from: "simulated_consent_channel"
  click_button "simulated_consent_allow"
end

When("I cancel on the simulated permission page") do
  click_button "simulated_consent_cancel"
end

Then("the simulated system of {string} holds the channel {string} and no messages") do |name, channel|
  connection = IntegrationConnection.find_by!(name:)
  channels = connection.integration_simulated_records.of_type("Channel").map { |r| r.fields["name"] }
  expect(channels).to eq([channel])
  expect(messages_of(connection)).to be_none
end

Then("the Slack mock answered the sign-in with Slack's response shape") do
  call = IntegrationSimulatedApiCall.where(entity_id: integration_entity.id).where("url LIKE ?", "%oauth.v2.access%").last
  expect(call.status).to eq(200)
  json = JSON.parse(call.response_body)
  expect(json).to include("ok" => true, "scope" => SlackProvider::SCOPES.join(","), "token_type" => "bot")
  expect(json.dig("incoming_webhook", "channel")).to eq("#simulated")
  expect(json["access_token"]).to eq("[masked]")
end

Then("no request left CapHive") do
  expect(a_request(:any, //)).not_to have_been_made
end

When("I send a test message on it") do
  visit integration_connection_path(@connection)
  click_button "Send test message"
end

When("I send a test message on the first one") do
  @connection = @sim_connections.first
  step "I send a test message on it"
end

Then("its simulated channel holds the message {string}") do |text|
  expect(messages_of(@connection).map { |r| r.fields["text"] }).to eq([text])
end

Then("its Activity has a delivered test message") do
  run = @connection.integration_sync_runs.where(kind: "test_message").last
  expect(run.status).to eq("succeeded")
  expect(run.display_status).to eq("Delivered")
end

Then("its newest API call is a POST to its webhook with the secret masked, status {int} and body {string}") do |status, body|
  call = @connection.integration_simulated_api_calls.newest_first.first
  expect(call.http_method).to eq("POST")
  expect(call.url).to match(%r{\Ahttps://hooks\.slack\.com/services/TSIM\d+/BSIM\w+/\*\*\*\z})
  expect(call.status).to eq(status)
  expect(call.response_body).to eq(body)
end

Then("the Slack mock caller reproduces Slack's documented example signature") do
  docs = IntegrationsSimulatedSystemsSteps
  signature = SlackMockCaller.sign(docs::SLACK_DOC_BODY, docs::SLACK_DOC_TIMESTAMP, secret: docs::SLACK_DOC_SECRET)
  expect(signature).to eq(docs::SLACK_DOC_SIGNATURE)
end

Then("only the first one's simulated channel holds a message") do
  first, *others = @sim_connections
  expect(messages_of(first).count).to eq(1)
  others.each { |other| expect(messages_of(other)).to be_none }
end

Given("the simulated connection is removed") do
  @old_token = @connection.reload.credentials_hash["access_token"]
  IntegrationSimulation.new(execute: true, out: StringIO.new).remove(@connection.id)
end

Then("its simulated channel still holds {int} messages") do |count|
  expect(messages_of(@connection.reload).count).to eq(count)
end

Given("Slack accepts messages on that connection's webhook") do
  stub_request(:post, "https://hooks.slack.com/services/x").to_return(status: 200, body: "ok")
end

Then("the real Slack webhook received the test message") do
  text = @connection.connector.welcome_text(@connection)
  expect(a_request(:post, "https://hooks.slack.com/services/x").with(body: hash_including("text" => text))).to have_been_made
end

Then("nothing was simulated or logged for it") do
  expect(@connection.integration_simulated_records).to be_none
  expect(@connection.integration_simulated_api_calls).to be_none
end

Then("its message id looks like a Slack timestamp and its channel id like a Slack channel id") do
  expect(messages_of(@connection).first.external_id).to match(/\A\d{10}\.\d{6}\z/)
  expect(@connection.integration_simulated_records.of_type("Channel").first.external_id).to match(/\AC[A-Z0-9]{8}\z/)
end

When("a simulated Slack sign-in code is exchanged twice") do
  provider = SlackProvider.new
  code = IntegrationSimulatedConsent.issue!(provider_key: "slack", entity_id: integration_entity.id, user_id: @user.id,
                                            redirect_uri: provider.redirect_uri, choice: provider.simulated_default_choice)
  @first_grant = provider.exchange_code(code:, simulated: true, entity_id: integration_entity.id)
  begin
    provider.exchange_code(code:, simulated: true, entity_id: integration_entity.id)
  rescue IntegrationProvider::Error => e
    @second_error = e
  end
end

Then("the first exchange succeeds and the second is refused with {string}") do |error|
  expect(@first_grant.settings["simulated"]).to be(true)
  expect(@second_error).to be_a(IntegrationProvider::Refused)
  expect(@second_error.message).to eq(error)
end

When("its client is asked to fetch {string}") do |url|
  @connection.connector.http_for(@connection).get(url)
rescue IntegrationProvider::Error => e
  @error = e
end

Then("the simulated request is refused with {string}") do |message|
  expect(@error).to be_a(IntegrationProvider::Rejected)
  expect(@error.message).to eq(message)
end

When("its Slack client posts an empty message to its webhook") do
  SlackClient.new(http: @connection.connector.http_for(@connection))
             .post_webhook(@connection.credentials_hash["webhook_url"], { text: "" })
rescue IntegrationProvider::Error => e
  @error = e
end

Then("the client reports Slack rejected it with {string}") do |code|
  expect(@error).to be_a(IntegrationProvider::Rejected)
  expect(@error.message).to eq(code)
end

When("its old token is used to revoke again") do
  http = @connection.connector.http_for(@connection.reload)
  @mock_response = http.post("https://slack.com/api/auth.revoke") { |req| req.headers["Authorization"] = "Bearer #{@old_token}" }
end

Then("the Slack mock answers {string}") do |error|
  expect(JSON.parse(@mock_response.body)["error"]).to eq(error)
end

When("its client calls Slack method {string}") do |method|
  @mock_response = @connection.connector.http_for(@connection).post("https://slack.com/api/#{method}")
end

Then("the Slack mock answers status {int} with {string}") do |status, error|
  expect(@mock_response.status).to eq(status)
  expect(JSON.parse(@mock_response.body)["error"]).to eq(error)
end

When("the Slack mock caller is asked to deliver to {string}") do |url|
  IntegrationMockCaller.for("slack", @connection).deliver(path: url, body: "")
rescue IntegrationMockCaller::NotCapHive => e
  @error = e
end

Then("it refuses with {string}") do |message|
  expect(@error.message).to eq(message)
end
