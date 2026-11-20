# Slack's API, mocked in process for simulated connections
# (openspec/changes/integration-simulated-systems, card ③). Implements only the endpoints CapHive's
# SlackClient calls, with Slack's request checks, response shapes and error codes. Anything else on
# slack.com answers unknown_method. Worked examples H1, H2, E15, X2–X4.
class SlackMockApi
  HOSTS = %w[slack.com hooks.slack.com].freeze
  CLIENT_ID = "simulated-client".freeze
  CLIENT_SECRET = "simulated-secret".freeze
  TEXT_LIMIT = 40_000

  def hosts = HOSTS

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    @entity_id = env["integrations.entity_id"]
    route(request)
  end

  private

  def route(request)
    case [request.host, request.request_method, request.path]
    in ["slack.com", "POST", "/api/oauth.v2.access"] then oauth_access(request)
    in ["slack.com", "POST", "/api/auth.revoke"] then revoke(request)
    in ["slack.com", _, %r{\A/api/}] then json(404, ok: false, error: "unknown_method") # X4
    in ["hooks.slack.com", "POST", %r{\A/services/[^/]+/[^/]+/[^/]+\z}] then webhook(request)
    else text(404, "no_service")
    end
  end

  # H1 — Slack's oauth.v2.access response for a simulated workspace; E15 — a code works once
  def oauth_access(request)
    client_id, client_secret = basic_auth(request)
    return json(200, ok: false, error: "invalid_client_id") unless client_id == CLIENT_ID && client_secret == CLIENT_SECRET

    params = request.POST
    payload = IntegrationSimulatedConsent.redeem!("slack", params["code"].to_s)
    return json(200, ok: false, error: "invalid_code") unless payload
    return json(200, ok: false, error: "bad_redirect_uri") unless payload["redirect_uri"] == params["redirect_uri"]

    team_id = "TSIM#{payload['entity_id'].to_s.rjust(5, '0')}"
    channel = payload.dig("choice", "channel").presence || "#simulated"
    channel_id = payload.dig("choice", "channel_id").presence || "CSIM00001"
    hook = "https://hooks.slack.com/services/#{team_id}/BSIM#{SecureRandom.alphanumeric(7).upcase}/#{SecureRandom.alphanumeric(24)}"
    json(200, ok: true, app_id: "ASIMULATED", authed_user: { id: "USIM#{payload['user_id']}" },
              scope: "incoming-webhook", token_type: "bot", access_token: "xoxb-sim-#{SecureRandom.hex(16)}",
              bot_user_id: "BSIMBOT", team: { id: team_id, name: "Simulated workspace" }, enterprise: nil,
              is_enterprise_install: false,
              incoming_webhook: { channel:, channel_id:, configuration_url: "https://simulated.slack.com/services/#{team_id}",
                                  url: hook })
  end

  # X3 — a token that isn't this connection's live token answers invalid_auth
  def revoke(request)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
    live = @connection&.credentials_hash&.dig("access_token")
    return json(200, ok: false, error: "invalid_auth") unless live.present? && ActiveSupport::SecurityUtils.secure_compare(token, live)

    json(200, ok: true, revoked: true)
  end

  # H2 — posting to the connection's own webhook stores a Message; X2 — Slack's payload checks
  def webhook(request)
    issued = @connection&.credentials_hash&.dig("webhook_url")
    return text(404, "no_service") unless issued.present? && request.url == issued && !@connection.disconnected?

    payload = parse_json(request)
    return text(400, "invalid_payload") unless payload.is_a?(Hash)

    text_value = payload["text"].to_s
    return text(400, "no_text") if text_value.blank? && payload["blocks"].blank?
    return text(400, "invalid_payload") if text_value.length > TEXT_LIMIT

    channel = @connection.settings_hash["channel"].presence || "#simulated"
    IntegrationSimulatedRecord.write!(@connection, "Message", { "channel" => channel, "text" => text_value,
                                                                "blocks" => payload["blocks"] }.compact_blank, origin: "mock")
    text(200, "ok")
  rescue IntegrationSimulatorSchema::Invalid
    text(400, "invalid_payload")
  end

  def parse_json(request)
    JSON.parse(request.body.read.presence || "{}")
  rescue JSON::ParserError
    nil
  end

  def basic_auth(request)
    encoded = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Basic ")
    Base64.decode64(encoded).split(":", 2)
  end

  def json(status, body)
    [status, { "Content-Type" => "application/json; charset=utf-8" }, [body.to_json]]
  end

  def text(status, body)
    [status, { "Content-Type" => "text/plain; charset=utf-8" }, [body]]
  end
end
