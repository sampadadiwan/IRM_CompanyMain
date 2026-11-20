# The Slack connector. Phase 1: sign-in (OAuth v2, scope incoming-webhook — Slack's consent page has
# the channel picker) and revoke. Posting events and test messages arrive in phase 3.
# openspec/changes/integration-connections — design card ⑥ and D11.
class SlackProvider < IntegrationProvider
  SCOPES = %w[incoming-webhook].freeze

  def key = "slack"
  def label = "Slack"
  def description = "Post events to a channel"
  def capabilities = %i[push_events]
  def owner_types = ["Entity"]
  def authorize_host = "slack.com"
  def simulator_class = SlackSimulator

  def configured?
    client_id.present? && client_secret.present?
  end

  def authorize_url(state:)
    query = URI.encode_www_form(client_id:, scope: SCOPES.join(","), redirect_uri:, state:)
    "https://slack.com/oauth/v2/authorize?#{query}"
  end

  # H2 — Happy path: the grant names the channel; X1 — Error case: Slack rejects the code (Refused)
  def exchange_code(code:)
    json = client.oauth_access(code:, redirect_uri:)
    hook = json["incoming_webhook"] || {}
    team = json["team"] || {}
    raise IntegrationProvider::Rejected, "Slack did not return a channel" unless SlackClient.webhook_url?(hook["url"])

    channel = hook["channel"].to_s
    Grant.new(
      credentials: { "access_token" => json["access_token"], "webhook_url" => hook["url"] },
      expires_at: nil,
      external_account_id: [team["id"], hook["channel_id"]].compact.join("/"),
      external_account_name: team["name"],
      name: "Slack · #{channel}".truncate(100),
      settings: { "granted_scopes" => json["scope"].to_s.split(","), "channel" => channel,
                  "channel_id" => hook["channel_id"], "team_id" => team["id"] }
    )
  end

  # H5 — Happy path: Disconnect asks Slack to revoke the token
  def revoke(connection)
    token = connection.credentials_hash["access_token"]
    client.revoke(token) if token.present?
    true
  end

  private

  def client
    SlackClient.new(client_id:, client_secret:)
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
