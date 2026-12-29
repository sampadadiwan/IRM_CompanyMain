# The Slack connector: sign-in (OAuth v2, scope incoming-webhook — Slack's consent page has the channel
# picker), revoke, test messages and event messages (with the investor-details opt-in, D14).
# Real connections sign in and are checked with the firm's own Slack app (SlackApp, slack-firm-owned-app
# D5, D10): there is no Slack app shared between firms, and the region holds no Slack keys.
# The same code serves real and simulated connections; only the HTTP connection differs
# (integration-simulated-systems D1/D2). openspec/changes/integration-connections — card ⑥, D11.
class SlackProvider < IntegrationProvider
  # incoming-webhook posts events; the rest let people save messages into CapHive (slack-capture)
  SCOPES = %w[incoming-webhook commands users:read users:read.email].freeze
  CAPTURE_SCOPES = %w[commands users:read users:read.email].freeze
  SIGNATURE_WINDOW = 300

  def key = "slack"
  def label = "Slack"
  def description = "Post events to a channel"
  def capabilities = %i[push_events]
  def supported_events = IntegrationEvents.keys
  def owner_types = ["Entity"]
  def authorize_host = "slack.com"
  # slack-firm-owned-app D5 — Slack refuses the firm's Client ID or Client Secret
  KEY_ERRORS = %w[invalid_client_id bad_client_secret invalid_client].freeze
  NO_APP_MESSAGE = "Set up your Slack app first: Integrations › Slack › Set up.".freeze
  KEYS_REFUSED_MESSAGE = "Slack didn't accept your app's Client ID or Client Secret. Check them on Your Slack app, then click Connect again.".freeze

  # The simulated workspace's seed channel (slack/simulator/seed.yml)
  def simulated_default_choice = { "channel" => "#simulated", "channel_id" => "CSIM00001" }
  def simulated_connection_name = "Slack · #simulated (simulated)"
  def test_message? = true
  # slack-firm-owned-app — each firm connects through its own Slack app (SlackApp), never one shared by CapHive
  def firm_app? = true
  def investor_details_opt_in? = true
  def fund_filter? = true

  # webhook-out-v2 H3 — the message's text as the channel shows it
  def message_preview(connection, run)
    return nil unless run.kind == "event_delivery" && run.payload.is_a?(Hash) && run.payload["event"].present?

    CGI.unescapeHTML(SlackMessageBuilder.build(run.payload, details: investor_details(connection, run.payload))["text"].to_s)
  end

  # The simulated workspace's channels, from its starting data
  def simulated_consent_choices
    IntegrationSimulatorSchema.for(key).seed_records.select { |row| row["record_type"] == "Channel" }.map do |row|
      name = row.dig("fields", "name")
      { "label" => name, "value" => row["external_id"], "choice" => { "channel" => name, "channel_id" => row["external_id"] } }
    end
  end

  def simulated_consent_text
    { request: "CapHive is requesting permission to access the Simulated workspace Slack workspace.",
      detail: "CapHive will be able to post messages to the channel you choose.", prompt: "Where should CapHive post?" }
  end

  # Simulated Slack users are the firm's active users, so a Slack action maps to a real CapHive user
  # (integration-showcase card ①); kept on reset
  def simulated_dynamic_seed(connection)
    connection.entity.employees.active.select(:id, :first_name, :last_name, :email).map do |user|
      { "record_type" => "User", "fields" => { "name" => user.full_name.presence || user.email, "email" => user.email } }
    end
  end

  # slack-firm-owned-app — no region setup: each firm brings its own app (Connect needs it, sign_in_extra)
  def configured? = true

  # X5 — the firm's own app's Client ID, carried in the signed state; refused until the app's keys are saved
  def sign_in_extra(_params, _connection, entity: nil)
    app = entity && SlackApp.ready_for(entity.id)
    raise IntegrationProvider::Rejected.new("no slack app", plain: NO_APP_MESSAGE) unless app

    { "client_id" => app.client_id }
  end

  def authorize_url_for(state:, extra: {})
    query = URI.encode_www_form(client_id: extra["client_id"], scope: SCOPES.join(","), redirect_uri:, state:)
    "https://slack.com/oauth/v2/authorize?#{query}"
  end

  # H2 — Happy path: the grant names the channel; X1 — Error case: Slack rejects the code (Refused).
  # simulated: the same exchange, sent to the Slack mock (integration-simulated-systems H1).
  # slack-firm-owned-app X6, X7 — a real sign-in uses the firm's own app's keys; Slack refusing them, or a
  # workspace other than the one the app is fixed to, creates nothing (WrongAccount: the existing refusal)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    json = if simulated
             simulated_client(http_for_simulated_signin(entity_id)).oauth_access(code:, redirect_uri:)
           else
             firm_oauth_access(entity_id, code, redirect_uri)
           end
    hook = json["incoming_webhook"] || {}
    team = json["team"] || {}
    raise IntegrationProvider::Rejected, "Slack did not return a channel" unless SlackClient.webhook_url?(hook["url"])

    check_workspace!(entity_id, team) unless simulated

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

  # H2 (simulated-systems), H17 (connections) — the test message, through the connection's own webhook;
  # real or mocked by http_for. slack-firm-owned-app D7 — also the welcome posted on every connect.
  def test_message(connection)
    client(http_for(connection)).post_webhook(connection.credentials_hash["webhook_url"], { text: welcome_text(connection) })
  end

  def welcome_on_connect? = true

  # D6 — the first real connect fixes the firm's app to its workspace (a later other one is refused in exchange_code)
  def connected(connection, simulated: false)
    return if simulated

    SlackApp.ready_for(connection.entity_id)&.fix_workspace!(connection.settings_hash["team_id"], connection.external_account_name)
  end

  # Saving from Slack starts switched off on every connection, so until it is on the message says how to switch it on
  def welcome_text(connection)
    "CapHive is connected to this channel. Alerts for #{connection.entity.name} will appear here.\n#{welcome_capture_line(connection)}"
  end

  def welcome_capture_line(connection)
    return "To check saving to CapHive works, type /caphive help" if connection.capture_enabled?

    "To save Slack messages to CapHive, a company admin first switches it on in CapHive: " \
      "Settings › Integrations › #{connection.name} › Capture. Then type /caphive help"
  end

  # H14–H16 — one message per event; H18 — the payment sentence with names when the connection opted
  # in. The payload has no investor data, so the remittance is looked up here, through the firm (D14).
  def deliver_event(connection, payload)
    message = SlackMessageBuilder.build(payload, details: investor_details(connection, payload))
    client(http_for(connection)).post_webhook(connection.credentials_hash["webhook_url"], message)
  end

  # ── Capture (slack-capture card ⑦) ─────────────────────────────────────────────────────────────
  def capture? = true
  def inbound_account_key(grant) = grant.settings["team_id"].presence

  # E9, X15 — older connections were granted incoming-webhook only
  def capture_ready?(connection)
    (CAPTURE_SCOPES - Array(connection.settings_hash["granted_scopes"])).empty?
  end

  # X1, X2, X16 — Slack's v0 signature over the raw body, within 5 minutes. Returns true when it was
  # signed by the simulated app (then only simulated connections can be reached — the finder checks).
  # slack-firm-owned-app ④ D3, D4 — at a firm's address (slack_app) only that firm's own Signing Secret
  # is accepted, and the outcome is the firm's Saving check; without an address only the simulated app's.
  def verify_inbound!(request, slack_app: nil)
    timestamp = request.headers["X-Slack-Request-Timestamp"].to_s
    signature = request.headers["X-Slack-Signature"].to_s
    raise InboundInvalid, "stale" unless timestamp.match?(/\A\d+\z/) && (Time.current.to_i - timestamp.to_i).abs <= SIGNATURE_WINDOW

    base = "v0:#{timestamp}:#{request.raw_post}"
    return verify_firm_app!(slack_app, base, signature) if slack_app
    return true if signed?(SlackMockCaller::SIGNING_SECRET, base, signature)

    raise InboundInvalid, "signature"
  end

  def parse_inbound(request, simulated:)
    params = Rack::Utils.parse_nested_query(request.raw_post)
    params["payload"].present? ? SlackInboundParser.interaction(JSON.parse(params["payload"]), simulated:) : SlackInboundParser.command(params, simulated:)
  rescue JSON::ParserError
    raise InboundInvalid, "payload"
  end

  def render(reply, inbound)
    SlackInboundReplies.render(self, reply, inbound)
  end

  def help_text
    "Save Slack messages to CapHive:\n• On a message: More actions › *Save to CapHive*\n" \
      "• `/caphive note <investor>: <text>`\n• `/caphive task <investor>: <text> due Nov 28 @name`\n" \
      "• `/caphive event <investor>: <title> Nov 25 15:00-15:30`"
  end

  def usage_text = "Use /caphive note <investor>: <text> (or task / event). /caphive help shows more."

  def lookup_user_email(connection, user_id)
    lookup_user(connection, user_id)&.dig("email")
  end

  def lookup_user_name(connection, user_id)
    user = lookup_user(connection, user_id)
    user && (user["real_name"].presence || user["name"])
  end

  # Opens the form with the message text converted (mentions → names) and the poster's name
  def open_form(connection, inbound, defaults)
    names = SlackTextConverter.mentioned_ids(inbound.raw["message_text"]).index_with { |id| lookup_user_name(connection, id) }
    attrs = defaults[:attrs]
    attrs = attrs.merge(text: SlackTextConverter.call(inbound.raw["message_text"], names:, files: inbound.raw["files"].to_i)) if inbound.raw.key?("message_text")
    context = inbound.context.merge("poster" => (lookup_user_name(connection, inbound.context["poster_id"]) if inbound.context["poster_id"]))
    metadata = { "source" => inbound.source, "context" => context.slice("place", "poster", "permalink").compact }
    view = SlackCaptureViews.form(defaults.merge(attrs:), metadata)
    client(http_for(connection)).views_open(bot_token(connection), inbound.raw["trigger_id"], view)
    true
  end

  # The form's "Save as" changed: the same form with that kind's fields. A newer change wins: Slack refuses an
  # update made from an older copy of the form (hash_conflict), and that is not an error.
  def switch_form(connection, inbound)
    view = SlackCaptureViews.switched(inbound.raw["view"], inbound.kind)
    client(http_for(connection)).views_update(bot_token(connection), inbound.raw["view_id"], inbound.raw["view_hash"], view)
    true
  rescue IntegrationProvider::Rejected => e
    raise unless e.message == "hash_conflict"

    false
  end

  # An ephemeral reply to a shortcut (Slack shows nothing from the HTTP answer to a message_action)
  def respond(connection, inbound, text)
    url = inbound.raw["response_url"]
    return false if url.blank?

    client(connection ? http_for(connection) : real_http).post_response(url, { response_type: "ephemeral", text: })
  end

  # H5 — Happy path: Disconnect asks Slack to revoke the token
  def revoke(connection)
    token = connection.credentials_hash["access_token"]
    client(http_for(connection)).revoke(token) if token.present?
    true
  end

  private

  def lookup_user(connection, user_id)
    @user_cache ||= {}
    @user_cache[[connection.id, user_id]] ||= client(http_for(connection)).users_info(bot_token(connection), user_id)&.dig("user")&.then do |user|
      profile = user["profile"] || {}
      { "email" => profile["email"], "real_name" => profile["real_name"].presence || user["real_name"], "name" => user["name"] }
    end
  end

  def bot_token(connection) = connection.credentials_hash["access_token"].to_s

  def signed?(secret, base, signature)
    expected = "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, base)}"
    ActiveSupport::SecurityUtils.secure_compare(expected, signature)
  end

  # X8, X9 — only the firm's own secret; a failure is stamped on its Saving check (throttled)
  def verify_firm_app!(slack_app, base, signature)
    if slack_app.signing_secret.present? && signed?(slack_app.signing_secret, base, signature)
      slack_app.record_check!(:verified)
      return false
    end

    slack_app.record_check!(:failed)
    raise InboundInvalid, "signature"
  end

  # X6 — Slack's own error code for keys it doesn't accept, in the admin's words
  def firm_oauth_access(entity_id, code, redirect_uri)
    app = SlackApp.ready_for(entity_id)
    raise IntegrationProvider::SignInRefused.new("no slack app", plain: NO_APP_MESSAGE) unless app

    SlackClient.new(client_id: app.client_id, client_secret: app.client_secret, http: real_http).oauth_access(code:, redirect_uri:)
  rescue IntegrationProvider::Rejected => e
    raise unless KEY_ERRORS.include?(e.message)

    raise IntegrationProvider::SignInRefused.new(e.message, plain: KEYS_REFUSED_MESSAGE)
  end

  # X7 (D6) — the app's workspace is fixed by its first connect (the controller fixes it after create)
  def check_workspace!(entity_id, team)
    app = SlackApp.ready_for(entity_id)
    return unless app&.workspace_mismatch?(team["id"])

    raise IntegrationConnection::WrongAccount.new("other workspace",
                                                  plain: "This Slack app is set up for the #{app.team_name} workspace. " \
                                                         "Connect from that workspace, or remove the app and set up a new one.")
  end

  # Only the investor's name and the collected amount, read at delivery time; nil falls back to the
  # fund-level sentence (also when the remittance has since been deleted)
  def investor_details(connection, payload)
    return nil unless payload["event"] == "capital_remittance.paid" && connection.settings_hash["include_investor_details"] == true

    remittance = connection.entity.capital_remittances.find_by(id: payload.dig("trigger", "id"))
    remittance && { investor: remittance.investor_name.presence || remittance.investor&.investor_name,
                    amount_cents: remittance.collected_amount_cents.to_s }
  end

  # Calls made with a connection's own token or webhook (no app keys needed)
  def client(http) = SlackClient.new(http:)

  # Simulated sign-in authenticates with the simulated app's client credentials, as a real Slack app
  # would with its own (the mock checks them)
  def simulated_client(http)
    SlackClient.new(client_id: SlackMockApi::CLIENT_ID, client_secret: SlackMockApi::CLIENT_SECRET, http:)
  end
end
