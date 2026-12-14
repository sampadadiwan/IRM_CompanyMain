# Slack's HTTP endpoints, stubbed for @integration_stubs scenarios (openspec/changes/integration-connections,
# LLD Test Plumbing). No scenario ever reaches Slack: WebMock blocks every outside request, so a
# simulator or a refusal path that tried to call out would fail loudly.
module SlackStubs
  TEST_CREDENTIALS = { client_id: "test-client-id", client_secret: "test-client-secret", signing_secret: "test-signing-secret" }.freeze

  def stub_slack_oauth_access(channel: "#fund-ops", channel_id: "C0FUND", team: "Alpha Capital", team_id: "T0ALPHA",
                              token: "xoxb-test-1", error: nil)
    body = if error
             { ok: false, error: }
           else
             { ok: true, access_token: token, scope: "incoming-webhook", team: { id: team_id, name: team },
               incoming_webhook: { channel:, channel_id:, url: "https://hooks.slack.com/services/#{team_id}/B01/xyz" } }
           end
    stub_request(:post, "https://slack.com/api/oauth.v2.access").to_return(status: 200, body: body.to_json,
                                                                           headers: { "Content-Type" => "application/json" })
  end

  def stub_slack_revoke(status: 200)
    body = status == 200 ? { ok: true, revoked: true }.to_json : "error"
    stub_request(:post, "https://slack.com/api/auth.revoke").to_return(status:, body:)
  end
end
World(SlackStubs)

Around("@integration_stubs") do |_scenario, block|
  require "webmock/cucumber"
  # The first scenario's World exists before webmock/cucumber is required here, so it doesn't get
  # WebMock's helpers (a_request, have_been_made) from the require's World(...) — add them directly.
  extend WebMock::API
  extend WebMock::Matchers if defined?(WebMock::Matchers)
  WebMock.enable!
  WebMock.disable_net_connect!(allow_localhost: true)
  SlackProvider.test_credentials = SlackStubs::TEST_CREDENTIALS
  SalesforceProvider.test_credentials = { client_id: "test-sf-client", client_secret: "test-sf-secret" }
  XeroProvider.test_credentials = { client_id: "test-xero-client", client_secret: "test-xero-secret" }
  HubspotProvider.test_credentials = { client_id: "test-hubspot-client", client_secret: "test-hubspot-secret" }
  DynamicsProvider.test_credentials = { client_id: "test-dynamics-client", client_secret: "test-dynamics-secret" }
  block.call
ensure
  SlackProvider.test_credentials = nil
  SalesforceProvider.test_credentials = nil
  XeroProvider.test_credentials = nil
  HubspotProvider.test_credentials = nil
  DynamicsProvider.test_credentials = nil
  TestMessengerProvider.emails = {}
  TestMessengerProvider.lookups = 0
  TestMessengerProvider.forms = []
  TestFetcherProvider.records = []
  TestFetcherProvider.failures = []
  TestFetcherProvider.fail_always = nil
  TestFetcherProvider.hold = nil
  IntegrationProviders.clear_test_registry!
  WebMock.reset!
  WebMock.allow_net_connect!
  WebMock.disable!
end
