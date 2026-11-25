# The Microsoft Teams connector (openspec/changes/teams-alerts): posts CapHive's events to a Teams channel
# through a Teams **Workflows** webhook ("Post to a channel when a webhook request is received") — the
# replacement for Office 365 connectors, which Microsoft retired. Added by a form like a webhook endpoint
# (D1): a name and the address Teams gives. The address is the credential (it carries a `sig`), so it is
# kept encrypted and only its host is shown (D2). Messages are Adaptive Cards (D3).
class TeamsProvider < IntegrationProvider
  SIMULATED_HOST = "teams.simulated.caphive.test".freeze
  TEST_MESSAGE = "CapHive is connected to this channel.".freeze

  def key = "teams"
  def label = "Microsoft Teams"
  def description = "Post events to a Teams channel"
  def capabilities = %i[push_events]
  def supported_events = IntegrationEvents.keys
  def owner_types = ["Entity"]
  def test_message? = true
  def fund_filter? = true
  def investor_details_opt_in? = true

  # Needs no app registered with Microsoft: a Workflows address is enough, in every region
  def configured? = true
  def connect_by_form? = true

  def simulated_connection_name = "Teams · simulated channel (simulated)"

  # The form's words (integration_webhooks/new)
  def form_text
    { title: "Add a Microsoft Teams channel", simulated_title: "Add a simulated Teams channel", button: "Add channel",
      placeholder: "https://prod-00.westeurope.logic.azure.com:443/workflows/…/triggers/manual/paths/invoke?…",
      address_help: "In Teams, open the channel › Workflows › “Post to a channel when a webhook request is received”, and paste the address it gives.",
      name_placeholder: "e.g. #fund-ops", next_steps: ["On the Events tab, choose which events to post.",
                                                       "Use <strong>Send test message</strong> to check the message reaches the channel."] }
  end

  # D1, X1–X3 — the address must be a Teams/Power Automate workflow address (and pass the webhook address rules)
  def grant_for(name:, url:, simulated: false)
    url = simulated ? simulated_url : TeamsAddress.check!(url).to_s
    host = URI.parse(url).host
    settings = { "address" => TeamsAddress.display(url) }
    settings["simulated"] = true if simulated
    grant = Grant.new(credentials: { "url" => url }, expires_at: nil, external_account_id: host.truncate(100),
                      external_account_name: host.truncate(255), name: name.to_s.strip.truncate(100), settings:)
    [grant, nil]
  end

  def check_url!(url) = TeamsAddress.check!(url)

  # Shown on the connection page instead of the address (which is a secret)
  def display_address(connection) = connection.settings_hash["address"]

  # Checked again on Reconnect
  def check_address!(connection)
    TeamsAddress.check!(connection.credentials_hash["url"]) unless connection.simulated?
  end

  def deliver_event(connection, payload)
    post(connection, TeamsCardBuilder.build(payload, details: investor_details(connection, payload)))
  end

  # webhook-out-v2 H3 — the card's text as the channel shows it
  def message_preview(connection, run)
    return nil unless run.kind == "event_delivery" && run.payload.is_a?(Hash) && run.payload["event"].present?

    card = TeamsCardBuilder.build(run.payload, details: investor_details(connection, run.payload))
    card.dig("attachments", 0, "content", "fallbackText")
  end

  def test_message(connection)
    post(connection, TeamsCardBuilder.text_card(TEST_MESSAGE))
  end

  private

  def post(connection, message)
    TeamsClient.new(http: connection.simulated? ? http_for(connection) : nil).post(connection.credentials_hash["url"].to_s, message.to_json, {})
  end

  # Same opt-in and lookup as Slack (D14): only the investor's name and the collected amount, read now
  def investor_details(connection, payload)
    return nil unless payload["event"] == "capital_remittance.paid" && connection.settings_hash["include_investor_details"] == true

    remittance = connection.entity.capital_remittances.find_by(id: payload.dig("trigger", "id"))
    remittance && { investor: remittance.investor_name.presence || remittance.investor&.investor_name,
                    amount_cents: remittance.collected_amount_cents.to_s }
  end

  def simulated_url
    "https://#{SIMULATED_HOST}/workflows/#{SecureRandom.hex(16)}/triggers/manual/paths/invoke?api-version=2016-06-01&sig=#{SecureRandom.hex(16)}"
  end
end
