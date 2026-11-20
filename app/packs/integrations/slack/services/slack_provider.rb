# The Slack connector: sign-in (OAuth v2, scope incoming-webhook — Slack's consent page has the channel
# picker), revoke, and test messages. Event messages arrive with integration-connections phase 3.
# The same code serves real and simulated connections; only the HTTP connection differs
# (integration-simulated-systems D1/D2). openspec/changes/integration-connections — card ⑥, D11.
class SlackProvider < IntegrationProvider
  SCOPES = %w[incoming-webhook].freeze

  def key = "slack"
  def label = "Slack"
  def description = "Post events to a channel"
  def capabilities = %i[push_events]
  def owner_types = ["Entity"]
  def authorize_host = "slack.com"
  TEST_MESSAGE = "CapHive is connected to this channel.".freeze

  # The simulated workspace's seed channel (slack/simulator/seed.yml)
  def simulated_default_choice = { "channel" => "#simulated", "channel_id" => "CSIM00001" }
  def simulated_connection_name = "Slack · #simulated (simulated)"

  def configured?
    client_id.present? && client_secret.present?
  end

  def authorize_url(state:)
    query = URI.encode_www_form(client_id:, scope: SCOPES.join(","), redirect_uri:, state:)
    "https://slack.com/oauth/v2/authorize?#{query}"
  end

  # H2 — Happy path: the grant names the channel; X1 — Error case: Slack rejects the code (Refused).
  # simulated: the same exchange, sent to the Slack mock (integration-simulated-systems H1).
  def exchange_code(code:, simulated: false, entity_id: nil)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = client(http, simulated:).oauth_access(code:, redirect_uri:)
    hook = json["incoming_webhook"] || {}
    team = json["team"] || {}
    raise IntegrationProvider::Rejected, "Slack did not return a channel" unless SlackClient.webhook_url?(hook["url"])

    channel = hook["channel"].to_s
    settings = { "granted_scopes" => json["scope"].to_s.split(","), "channel" => channel,
                 "channel_id" => hook["channel_id"], "team_id" => team["id"] }
    settings["simulated"] = true if simulated
    Grant.new(
      credentials: { "access_token" => json["access_token"], "webhook_url" => hook["url"] },
      expires_at: nil,
      external_account_id: [team["id"], hook["channel_id"]].compact.join("/"),
      external_account_name: team["name"],
      name: "Slack · #{channel}#{' (simulated)' if simulated}".truncate(100),
      settings:
    )
  end

  # H2 (simulated-systems), H17 (connections) — the fixed test message, through the connection's own
  # webhook; real or mocked by http_for
  def test_message(connection)
    client(http_for(connection)).post_webhook(connection.credentials_hash["webhook_url"], { text: TEST_MESSAGE })
  end

  # H5 — Happy path: Disconnect asks Slack to revoke the token
  def revoke(connection)
    token = connection.credentials_hash["access_token"]
    client(http_for(connection)).revoke(token) if token.present?
    true
  end

  private

  # Simulated sign-in authenticates with the simulated app's client credentials, as a real Slack app
  # would with its own (the mock checks them)
  def client(http, simulated: false)
    if simulated
      SlackClient.new(client_id: SlackMockApi::CLIENT_ID, client_secret: SlackMockApi::CLIENT_SECRET, http:)
    else
      SlackClient.new(client_id:, client_secret:, http:)
    end
  end

  # Cucumber sets these (features/support/integrations/slack_stubs.rb); nil in every other environment,
  # where the region's credentials are the only source.
  cattr_accessor :test_credentials

  def client_id
    test_value(:client_id) || Rails.application.credentials.dig(:integrations, :slack, :client_id)
  end

  def client_secret
    test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :slack, :client_secret)
  end

  def test_value(key)
    Rails.env.test? ? test_credentials&.dig(key) : nil
  end
end
