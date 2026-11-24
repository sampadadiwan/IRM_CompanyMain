# The webhook connector: posts CapHive's events, signed, to an HTTPS address the firm gives — for any
# system CapHive has no connector for (openspec/changes/integration-webhook-out, D1).
# Connected by a form (IntegrationWebhooksController), not a sign-in; one connection per address.
# credentials (encrypted): secret, previous_secret, previous_until (D3, D9); settings: url.
# A simulated connection posts to the simulated receiver (D10) through the mock transport.
class WebhookProvider < IntegrationProvider
  VERSION = "2026-11".freeze
  ROTATION_OVERLAP = 24.hours
  SIMULATED_HOST = "hooks.simulated.caphive.test".freeze

  def key = "webhook"
  def label = "Webhook"
  def description = "Post events, signed, to any HTTPS address"
  def capabilities = %i[push_events]
  def supported_events = IntegrationEvents.keys
  def owner_types = ["Entity"]
  def test_message? = true

  # Needs no app registered with another system, so it is connectable in every region
  def configured? = true

  # Added by a form (D2), not an OAuth sign-in
  def connect_by_form? = true

  def simulated_connection_name = "Webhook · simulated receiver (simulated)"

  # H1 — what a new endpoint is created from; the secret is returned once to the controller to show
  def grant_for(name:, url:, simulated: false)
    secret = WebhookSignature.generate_secret
    url = simulated ? simulated_url : WebhookAddress.check!(url).to_s
    host = URI.parse(url).host
    settings = { "url" => url }
    settings["simulated"] = true if simulated
    grant = Grant.new(credentials: { "secret" => secret }, expires_at: nil, external_account_id: host.truncate(100),
                      external_account_name: host.truncate(255), name: name.to_s.strip.truncate(100), settings:)
    [grant, secret]
  end

  # D9 — a new secret now; the old one also signs for 24 hours. Returns the new secret (shown once).
  def rotate_secret!(connection)
    secret = WebhookSignature.generate_secret
    connection.with_lock do
      current = connection.credentials_hash["secret"]
      connection.update!(credentials: { "secret" => secret, "previous_secret" => current,
                                        "previous_until" => ROTATION_OVERLAP.from_now.iso8601 }.compact.to_json)
    end
    secret
  end

  # The secrets that sign a message now: the current one, then the previous one inside its overlap
  def signing_secrets(connection, now: Time.current)
    creds = connection.credentials_hash
    secrets = [creds["secret"]]
    until_at = creds["previous_until"].present? ? Time.zone.parse(creds["previous_until"]) : nil
    secrets << creds["previous_secret"] if creds["previous_secret"].present? && until_at && now < until_at
    secrets.compact_blank
  end

  def deliver_event(connection, payload)
    deliver_run(connection, nil, payload:)
  end

  # H2, E2 — one message per event; the delivery id is the Activity entry's, so it is the same on
  # every retry (D5). X10 — the payload has no investor fields (E30); the trigger is dropped too.
  def deliver_run(connection, run, payload: run.payload)
    data = payload.except("event", "occurred_at", "entity_id", "trigger")
    envelope = { "id" => delivery_id(run), "type" => payload["event"], "created" => payload["occurred_at"],
                 "version" => VERSION, "data" => data }
    post(connection, envelope, attempt: run&.attempts)
  end

  def test_message(connection)
    test_run(connection, nil)
  end

  # H3 — a ping, signed like any event
  def test_run(connection, run)
    envelope = { "id" => delivery_id(run), "type" => "ping", "created" => Time.current.utc.iso8601, "version" => VERSION,
                 "data" => { "message" => "CapHive is connected to this endpoint." } }
    post(connection, envelope, attempt: run&.attempts)
  end

  private

  def post(connection, envelope, attempt:)
    body = envelope.to_json
    headers = { "X-CapHive-Event" => envelope["type"], "X-CapHive-Delivery" => envelope["id"],
                "X-CapHive-Attempt" => [attempt.to_i, 1].max.to_s,
                "X-CapHive-Signature" => WebhookSignature.header(signing_secrets(connection), body) }
    WebhookClient.new(http: connection.simulated? ? http_for(connection) : nil).post(connection.settings_hash["url"].to_s, body, headers)
  end

  # A retried entry keeps the original's id (integration-usability H1), so the receiver can still de-duplicate
  def delivery_id(run)
    return "dlv_#{SecureRandom.hex(8)}" unless run

    "dlv_#{run.payload.is_a?(Hash) && run.payload['retry_of'].present? ? run.payload['retry_of'] : run.id}"
  end

  def simulated_url
    "https://#{SIMULATED_HOST}/c/#{SecureRandom.hex(16)}"
  end
end
