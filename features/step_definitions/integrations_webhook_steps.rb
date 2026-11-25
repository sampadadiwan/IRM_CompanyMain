# frozen_string_literal: true

# Webhook endpoints (openspec/changes/integration-webhook-out/business-rules.md). Reused:
# integrations_events_steps.rb (the call, remittances, "Raj approves the call", Activity entries),
# integrations_steps.rb (connections, alerts), webhook_stubs.rb (DNS, endpoint stubs, retry waits).

module IntegrationsWebhookSteps
  def create_webhook_endpoint(entity, name:, url:, events: [], simulated: false)
    provider = WebhookProvider.new
    grant, secret = provider.grant_for(name:, url:, simulated:)
    connection = IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: @user)
    connection.update!(subscribed_events: events)
    @webhook_secrets = [secret]
    connection
  end

  def webhook_connection
    @connection.reload
  end

  def last_webhook_request
    webhook_requests.last || raise("No request reached the endpoint")
  end

  def header_of(request, name)
    request[:headers].find { |key, _| key.casecmp?(name) }&.last
  end

  def signatures_of(request)
    header_of(request, "X-CapHive-Signature").to_s.split(",").filter_map { |part| part.delete_prefix("v1=") if part.start_with?("v1=") }
  end
end
World(IntegrationsWebhookSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("my entity has a webhook endpoint {string} at {string} subscribed to {string}") do |name, url, events|
  @webhook_url = url
  @connection = create_webhook_endpoint(integration_entity, name:, url:, events: events.split(",").map(&:strip))
end

Given("my entity has a webhook endpoint {string} at {string}") do |name, url|
  @webhook_url = url
  @connection = create_webhook_endpoint(integration_entity, name:, url:)
end

Given("my entity has a simulated webhook endpoint") do
  @connection = create_webhook_endpoint(integration_entity, name: WebhookProvider.new.simulated_connection_name, url: nil, simulated: true)
end

Given("the endpoint answers {int}") do |status|
  stub_webhook_endpoint(@webhook_url, { status:, body: "" })
end

Given("the endpoint answers {int} once, then {int}") do |first, second|
  stub_webhook_endpoint(@webhook_url, { status: first, body: "" }, { status: second, body: "" })
end

Given("the endpoint answers {int} with Retry-After {int} once, then {int}") do |first, after, second|
  stub_webhook_endpoint(@webhook_url, { status: first, body: "", headers: { "Retry-After" => after.to_s } }, { status: second, body: "" })
end

Given("the endpoint redirects to {string}") do |location|
  stub_webhook_endpoint(@webhook_url, { status: 302, body: "", headers: { "Location" => location } })
  stub_request(:any, location)
end

Given("{string} now resolves to {string}") do |host, ip|
  webhook_dns[host] = ip
end

# E5, E6 — rotated some hours ago: the previous secret's overlap is counted from then
Given("the secret was rotated {int} hour(s) ago") do |hours|
  travel_to(hours.hours.ago) { @webhook_secrets.unshift(WebhookProvider.new.rotate_secret!(webhook_connection)) }
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

When("I send a test message on the endpoint") do
  visit integration_connection_path(@connection)
  click_on "Send test message", match: :first
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("the endpoint received {int} request(s)") do |count|
  expect(webhook_requests.size).to eq(count)
end

Then("the endpoint received nothing") do
  expect(webhook_requests).to be_empty
  expect(a_request(:post, @webhook_url)).not_to have_been_made
end

Then("the message is a {string} with headers Event, Delivery and Signature") do |type|
  request = last_webhook_request
  body = JSON.parse(request[:body])
  expect(body["type"]).to eq(type)
  expect(body["version"]).to eq(WebhookProvider::VERSION)
  expect(header_of(request, "X-CapHive-Event")).to eq(type)
  expect(header_of(request, "X-CapHive-Delivery")).to eq(body["id"])
  expect(body["id"]).to match(/\Adlv_\d+\z/)
  expect(header_of(request, "X-CapHive-Signature")).to match(/\At=\d+,v1=\h{64}/)
  expect(header_of(request, "Content-Type")).to eq("application/json")
end

Then("its signature verifies with the secret") do
  request = last_webhook_request
  expect(WebhookSignature.valid?(header_of(request, "X-CapHive-Signature"), request[:body], [@webhook_secrets.first])).to be(true)
  expect(WebhookSignature.valid?(header_of(request, "X-CapHive-Signature"), request[:body], ["whsec_someone-else"])).to be(false)
end

Then("the message names the call {string} and the fund {string}") do |call, fund|
  data = JSON.parse(last_webhook_request[:body])["data"]
  expect(data.dig("subject", "name")).to eq(call)
  expect(data.dig("fund", "name")).to eq(fund)
end

Then("every request carried the same delivery id") do
  ids = webhook_requests.map { |request| header_of(request, "X-CapHive-Delivery") }
  expect(ids.size).to be > 1
  expect(ids.uniq.size).to eq(1)
  expect(webhook_requests.map { |request| header_of(request, "X-CapHive-Attempt") }).to eq((1..ids.size).map(&:to_s))
end

Then("the retry waited at least {int} seconds") do |seconds|
  expect(WebhookRetryWaits.waits.compact.map(&:to_i).max).to be >= seconds
end

Then("the redirect was not followed") do
  expect(a_request(:any, %r{\Ahttps://elsewhere\.example})).not_to have_been_made
end

Then("the message carries {int} signature(s): {string}") do |count, which|
  request = last_webhook_request
  expect(signatures_of(request).size).to eq(count)
  current, previous = @webhook_secrets
  header = header_of(request, "X-CapHive-Signature")
  expect(WebhookSignature.valid?(header, request[:body], [current])).to be(true)
  expect(WebhookSignature.valid?(header, request[:body], [previous])).to be(which.include?("old"))
end

# X10 — the message names the call and counts, never an investor
Then("the message has the paid count {int} of {int} and does not mention {string}") do |paid, total, name|
  request = last_webhook_request
  data = JSON.parse(request[:body])["data"]
  expect(data["figures"]).to eq("paid_count" => paid, "total_count" => total)
  expect(request[:body]).not_to include(name)
  expect(request[:body]).not_to include("@example.com")
  expect(request[:body]).not_to include(rhea_remittance.call_amount_cents.to_i.to_s)
  expect(data.keys).not_to include("trigger", "investor")
end

# ── Simulated receiver ────────────────────────────────────────────────────────────────────────────

Then("the simulated receiver lists a {string} with signature {string}") do |event, signature|
  delivery = webhook_connection.integration_simulated_records.live.of_type("Delivery").order(:id).last
  expect(delivery).to be_present
  expect(delivery.fields.slice("event", "signature")).to eq("event" => event, "signature" => signature)
end

Then("the console lists the {string} with {string}") do |event, signature|
  visit console_records_path("Delivery")
  expect(page).to have_text(event)
  expect(page).to have_text(signature)
end

Then("the simulated receiver holds {int} deliveries") do |count|
  expect(webhook_connection.integration_simulated_records.live.of_type("Delivery").count).to eq(count)
end

# ── Adding endpoints and the secret (webhook_connect.feature, security X4, X5, X9) ────────────────

When("I open the Add endpoint form") do
  visit new_integration_webhook_path
end

When("I add the endpoint {string} at {string}") do |name, url|
  fill_in "integration_webhook_name", with: name
  fill_in "integration_webhook_url", with: url
  click_button "integration_webhook_add"
end

Then("I see a signing secret starting {string}") do |prefix|
  @shown_secret = find("#integration_webhook_secret").text
  expect(@shown_secret).to start_with(prefix)
  connection = IntegrationConnection.where(entity_id: integration_entity.id, provider: "webhook").order(:id).last
  expect(connection.credentials_hash["secret"]).to eq(@shown_secret)
  @connection = connection
end

Then("I see a new signing secret starting {string}") do |prefix|
  secret = find("#integration_webhook_secret").text
  expect(secret).to start_with(prefix)
  expect(secret).not_to eq(@webhook_secrets.first)
  expect(webhook_connection.credentials_hash["secret"]).to eq(secret)
end

When("I open the secret page again") do
  visit secret_integration_webhook_path(@connection)
end

Then("I see no signing secret") do
  expect(page).to have_no_css("#integration_webhook_secret")
  expect(page).to have_no_text(@shown_secret)
end

Then("my entity has {int} webhook endpoint(s)") do |count|
  expect(IntegrationConnection.where(entity_id: integration_entity.id, provider: "webhook").count).to eq(count)
end

When("I rotate the secret") do
  click_button "confirm_rotate_#{@connection.id}"
end

Then("the endpoint's previous secret still signs for 24 hours") do
  creds = webhook_connection.credentials_hash
  expect(creds["previous_secret"]).to eq(@webhook_secrets.first)
  expect(Time.zone.parse(creds["previous_until"])).to be_within(1.minute).of(24.hours.from_now)
end

When("I post the Add endpoint form directly with {string} at {string}") do |name, url|
  rack_browser.post integration_webhooks_path, name:, url:
end

When("CapHive support signed in as me adds the endpoint {string} at {string}") do |name, url|
  @support_session = impersonation_session_for(@user)
  @support_session.post "/integrations/webhooks", params: { name:, url: }
  @support_session.follow_redirect! while @support_session.response.redirect?
end

Given("the other tenant {string} has a webhook endpoint {string} at {string}") do |tenant, name, url|
  entity = Entity.find_by!(name: tenant)
  set_entity_flag(entity, :enable_integrations)
  @connection = create_webhook_endpoint(entity, name:, url:)
end

Then("the other tenant's endpoint secret is unchanged") do
  expect(@connection.reload.credentials_hash["secret"]).to eq(@webhook_secrets.first)
  expect(@connection.credentials_hash["previous_secret"]).to be_nil
end
