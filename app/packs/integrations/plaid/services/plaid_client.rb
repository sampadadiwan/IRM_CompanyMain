# Thin client for Plaid's API (openspec/changes/plaid-bank-feed, LLD › External Integrations). Every call is a JSON POST
# carrying the app's client_id and secret; Plaid's error body ({error_type, error_code, error_message}) is mapped to the
# Integrations framework's errors so a pass is retried, refused or failed the framework's way (design card ④):
# - Refused (never retried, connection → Needs reconnecting): the bank login no longer works or was revoked (H5, E25)
# - Transient (retried 1/2/5/10/15 min): Plaid or the bank is busy or down (X9)
# - Mutation: transactions changed while paging — the pass restarts from its saved cursor (E15, D5)
# - Rejected (Failed, connection unchanged): anything else (X10, X4)
# Hosts are fixed per Plaid environment, never taken from data (security item 15). A simulated connection's HTTP is the
# in-process mock (IntegrationMockTransport), so the same client code runs in tests and demos.
class PlaidClient
  HOSTS = { "production" => "https://production.plaid.com", "sandbox" => "https://sandbox.plaid.com" }.freeze
  # A simulated connection's requests name Plaid's sandbox host but never leave CapHive: its HTTP is the mock transport
  # (by connection, not by host). One URL lets contracts.yml run against the mock and the real sandbox alike.
  SIMULATED_URL = HOSTS["sandbox"]

  # transactions/sync changed between two pages of one read (Plaid's TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION)
  class Mutation < IntegrationProvider::Transient; end

  REFUSED = %w[ITEM_LOGIN_REQUIRED ITEM_NOT_FOUND ACCESS_NOT_GRANTED INVALID_ACCESS_TOKEN USER_PERMISSION_REVOKED NO_ACCOUNTS
               ITEM_LOCKED INSTITUTION_NO_LONGER_SUPPORTED].freeze
  TRANSIENT = %w[RATE_LIMIT_EXCEEDED INSTITUTION_DOWN INSTITUTION_NOT_RESPONDING PRODUCT_NOT_READY INTERNAL_SERVER_ERROR
                 PLANNED_MAINTENANCE].freeze
  MUTATION = "TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION".freeze
  PAGE_SIZE = 500

  def initialize(http:, base_url:, client_id:, secret:)
    @http = http
    @base_url = base_url
    @client_id = client_id
    @secret = secret
  end

  # Link's one-time token (D2). client_user_id is CapHive's user id, never an email (E8); access_token opens Link in
  # update mode for a reconnect (H3).
  def link_token_create(client_user_id:, webhook:, access_token: nil, days_requested: 90)
    body = { client_name: "CapHive", user: { client_user_id: }, country_codes: ["US"], language: "en", webhook: }
    if access_token
      body[:access_token] = access_token
    else
      body[:products] = ["transactions"]
      body[:transactions] = { days_requested: }
    end
    post("/link/token/create", body)
  end

  # Plaid's sandbox shortcut for Link: a public token for a test bank, used by simulated connections (D2)
  def sandbox_public_token_create(institution_id:, webhook:)
    post("/sandbox/public_token/create", { institution_id:, initial_products: ["transactions"], options: { webhook: } })
  end

  # The public token from Link (or the sandbox) → the long-lived access token and the item id (H1)
  def exchange_public_token(public_token)
    post("/item/public_token/exchange", { public_token: })
  end

  def accounts_get(access_token)
    post("/accounts/get", { access_token: })
  end

  # The item's health and consent expiry (E20, H3)
  def item_get(access_token)
    post("/item/get", { access_token: })
  end

  # One page of what changed since the cursor (D5). Original descriptions carry the wire text the parsers read (A8).
  def transactions_sync(access_token:, cursor:, count: PAGE_SIZE)
    body = { access_token:, count:, options: { include_original_description: true } }
    body[:cursor] = cursor if cursor.present?
    post("/transactions/sync", body)
  end

  # H7 — tell Plaid to forget CapHive's access
  def item_remove(access_token)
    post("/item/remove", { access_token: })
  end

  # The public key Plaid signed a webhook with (D3)
  def webhook_verification_key_get(key_id)
    post("/webhook_verification_key/get", { key_id: })
  end

  private

  def post(path, body)
    response = @http.post("#{@base_url}#{path}", body.merge(client_id: @client_id, secret: @secret).to_json,
                          "Content-Type" => "application/json") do |req|
      req.options.open_timeout = 5
      req.options.timeout = 30
    end
    json = parse(response.body)
    return json if response.status == 200

    raise_for(response.status, json)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def parse(text)
    JSON.parse(text.to_s)
  rescue JSON::ParserError
    {}
  end

  # LLD › Error Mapping: Plaid's error code decides how the framework treats it; logs carry the code, never tokens
  def raise_for(status, json)
    code = json["error_code"].to_s
    message = "Plaid #{status} #{code}".strip
    raise Mutation, message if code == MUTATION
    raise IntegrationProvider::Refused.new(message, plain: refused_words(code)) if REFUSED.include?(code)
    raise IntegrationProvider::Transient.new(message, retry_after: nil) if status == 429 || status >= 500 || TRANSIENT.include?(code)

    raise IntegrationProvider::Rejected.new(message, plain: "Plaid refused the request (#{code.presence || status})")
  end

  def refused_words(code)
    case code
    when "ITEM_LOGIN_REQUIRED" then "The bank needs you to sign in again"
    when "USER_PERMISSION_REVOKED", "ACCESS_NOT_GRANTED" then "The bank's account holder withdrew CapHive's access"
    else "Plaid refused CapHive's access (#{code})"
    end
  end
end
