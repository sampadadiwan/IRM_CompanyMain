# Thin HTTP client for the Slack calls the Slack connector makes. Logging is off (bodies carry tokens
# and webhook URLs); errors surface as Slack's error code only.
# openspec/changes/integration-connections — design card ⑥, LLD External Integrations.
class SlackClient
  API = "https://slack.com/api".freeze
  WEBHOOK_HOST = "hooks.slack.com".freeze

  # Slack answers that mean CapHive's access is gone (Refused, never retried)
  ACCESS_ERRORS = %w[invalid_code invalid_auth token_revoked account_inactive invalid_token
                     action_prohibited no_service channel_not_found channel_is_archived].freeze

  # http: the Faraday connection from IntegrationProvider#http_for — the network, or the Slack mock for a
  # simulated connection (integration-simulated-systems D2). The client never builds its own.
  def initialize(http:, client_id: nil, client_secret: nil)
    @http = http
    @client_id = client_id
    @client_secret = client_secret
  end

  # oauth.v2.access — exchanges a sign-in code for a token and the incoming webhook
  def oauth_access(code:, redirect_uri:)
    response = connection.post("#{API}/oauth.v2.access") do |req|
      req.headers["Authorization"] = "Basic #{Base64.strict_encode64("#{@client_id}:#{@client_secret}")}"
      req.headers["Content-Type"] = "application/x-www-form-urlencoded"
      req.body = URI.encode_www_form(code:, redirect_uri:)
    end
    api_json!(response)
  end

  # auth.revoke — best effort; callers swallow errors (E5)
  def revoke(token)
    response = connection.post("#{API}/auth.revoke") do |req|
      req.headers["Authorization"] = "Bearer #{token}"
    end
    api_json!(response)
  end

  # users.info — the sender's email and name (slack-capture card ③); short timeouts, Slack's 3 s limit
  def users_info(token, user_id)
    response = connection.get("#{API}/users.info") do |req|
      req.headers["Authorization"] = "Bearer #{token}"
      req.params["user"] = user_id.to_s
      short_timeouts(req)
    end
    api_json!(response)
  rescue IntegrationProvider::Rejected => e
    raise unless e.message == "user_not_found"

    nil
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  # views.open — the Save to CapHive form (slack-capture card ⑦)
  def views_open(token, trigger_id, view)
    response = connection.post("#{API}/views.open") do |req|
      req.headers["Authorization"] = "Bearer #{token}"
      req.headers["Content-Type"] = "application/json; charset=utf-8"
      req.body = { trigger_id:, view: }.to_json
      short_timeouts(req)
    end
    api_json!(response)
  rescue IntegrationProvider::Rejected => e
    raise IntegrationProvider::Transient, e.message if e.message == "expired_trigger_id"

    raise
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  # views.update — the open form with the chosen kind's fields; hash makes Slack refuse an update from an older copy
  def views_update(token, view_id, hash, view)
    response = connection.post("#{API}/views.update") do |req|
      req.headers["Authorization"] = "Bearer #{token}"
      req.headers["Content-Type"] = "application/json; charset=utf-8"
      req.body = { view_id:, hash: hash.presence, view: }.compact.to_json
      short_timeouts(req)
    end
    api_json!(response)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  # An ephemeral reply to a shortcut through its response_url (only hooks.slack.com)
  def post_response(url, body)
    return false unless self.class.webhook_url?(url)

    connection.post(url) do |req|
      req.headers["Content-Type"] = "application/json"
      req.body = body.to_json
      short_timeouts(req)
    end
    true
  rescue Faraday::Error
    false
  end

  # POST a message to an incoming webhook URL (only hooks.slack.com is ever called)
  def post_webhook(url, body)
    raise IntegrationProvider::Rejected, "Slack webhook address is not a Slack address" unless self.class.webhook_url?(url)

    response = connection.post(url) do |req|
      req.headers["Content-Type"] = "application/json"
      req.body = body.to_json
    end
    classify_webhook!(response)
  end

  def self.webhook_url?(url)
    uri = URI.parse(url.to_s)
    uri.is_a?(URI::HTTPS) && uri.host == WEBHOOK_HOST
  rescue URI::InvalidURIError
    false
  end

  private

  def connection
    @http
  end

  def short_timeouts(req)
    req.options.open_timeout = 1.0
    req.options.timeout = 1.2
  end

  def api_json!(response)
    raise_transient!(response) if response.status == 429 || response.status >= 500

    json = JSON.parse(response.body.to_s)
    return json if json["ok"]

    error = json["error"].to_s
    raise IntegrationProvider::Refused, error if ACCESS_ERRORS.include?(error)

    raise IntegrationProvider::Rejected, error
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Slack sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  # Webhook answers are plain text: "ok" or an error code
  def classify_webhook!(response)
    return true if response.status == 200

    raise_transient!(response) if response.status == 429 || response.status >= 500
    code = response.body.to_s.strip.first(60)
    raise IntegrationProvider::Refused, code if [403, 404, 410].include?(response.status)

    raise IntegrationProvider::Rejected, code
  end

  def raise_transient!(response)
    raise IntegrationProvider::Transient.new("HTTP #{response.status}", retry_after: response.headers["Retry-After"]&.to_i)
  end
end
