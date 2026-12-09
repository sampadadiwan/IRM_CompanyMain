require "jwt"

# Plaid's API, mocked in process for simulated bank feeds (openspec/changes/plaid-bank-feed, LLD › Test Plumbing). Only
# what PlaidClient calls, with Plaid's paths, JSON and error bodies ({error_type, error_code, error_message}).
# - Sign-in: link/token/create and sandbox/public_token/create need no connection; the public token carries a random id
#   that exchange turns into the access token and item id (stateless, like Plaid's sandbox). Institution "ins_fail"
#   produces a public token exchange refuses (X4).
# - transactions/sync: the connection's Transaction records changed since the cursor — created → added, edited →
#   modified, deleted → removed — paged by the Item record's PageSize; MutateOnPage answers the pagination mutation once.
# - Webhooks: the mock signs with a per-process EC P-256 key it also serves at webhook_verification_key/get (H6, X6–X8).
class PlaidMockApi
  HOST = URI.parse(PlaidClient::SIMULATED_URL).host
  HOSTS = [HOST].freeze
  CLIENT_ID = "simulated-plaid-client".freeze
  SECRET = "simulated-plaid-secret".freeze
  KEY_ID = "simulated-plaid-key".freeze
  # The random part of a token this mock issued
  ISSUED = /\A\h{32}\z/
  # The simulated banks offered on the simulated Link page: [institution id, name]
  INSTITUTIONS = [["ins_56", "Chase"], ["ins_fail", "Platypus Bank (simulated failure)"]].freeze
  # The simulated bank's accounts: [mask, name, subtype]. Each fund banks on its own account, so there are enough for a
  # firm to give several USD funds one each (E42); 4521 and 7788 are the accounts the scenarios name.
  ACCOUNTS = [["4521", "Operating checking", "checking"], ["7788", "Money market savings", "savings"],
              ["3306", "Collections checking", "checking"], ["6142", "Operating checking II", "checking"],
              ["8850", "Subscription checking", "checking"], ["2297", "Escrow checking", "checking"]].freeze
  FAULTS = { "rate_limited" => [429, "RATE_LIMIT_ERROR", "RATE_LIMIT_EXCEEDED"],
             "unavailable" => [500, "API_ERROR", "INTERNAL_SERVER_ERROR"],
             "field_rejected" => [400, "INVALID_REQUEST", "INVALID_FIELD"] }.freeze

  def hosts = HOSTS

  # The key simulated webhooks are signed with; one per process (the Capybara server runs in the test's process)
  def self.signing_key
    @signing_key ||= OpenSSL::PKey::EC.generate("prime256v1")
  end

  # A Plaid-Verification header for a body, as Plaid signs one: ES256 JWT, kid, iat, request_body_sha256 (H6, X7, X8)
  def self.verification_header(body, iat: Time.now.to_i)
    payload = { "iat" => iat, "request_body_sha256" => Digest::SHA256.hexdigest(body) }
    JWT.encode(payload, signing_key, "ES256", { "kid" => KEY_ID })
  end

  def self.account_id(mask, item_id) = "acct#{mask}#{Digest::SHA256.hexdigest(item_id.to_s)[0, 28]}"

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(fault)
    end
    return error(404, "INVALID_REQUEST", "NOT_FOUND", "not found") unless request.post?

    @body = JSON.parse(request.body.read.to_s)
    return error(400, "INVALID_INPUT", "INVALID_API_KEYS", "invalid client_id or secret") unless @body["client_id"] == CLIENT_ID && @body["secret"] == SECRET

    route(request.path)
  rescue JSON::ParserError
    error(400, "INVALID_REQUEST", "INVALID_BODY", "body is not JSON")
  end

  private

  def route(path)
    case path
    when "/link/token/create" then link_token
    when "/sandbox/public_token/create" then sandbox_public_token
    when "/item/public_token/exchange" then exchange
    when "/accounts/get" then with_item { |item_id| json("accounts" => accounts(item_id), "item" => item_json(item_id)) }
    when "/item/get" then with_item { |item_id| json("item" => item_json(item_id)) }
    when "/transactions/sync" then with_item { |item_id| transactions_sync(item_id) }
    when "/item/remove" then with_item { |_| json({}) }
    when "/webhook_verification_key/get" then verification_key
    else error(404, "INVALID_REQUEST", "NOT_FOUND", "not found")
    end
  end

  # Update mode (an access token given) is a fresh sign-in: like a bank, the mock renews a consent end date it has (E20)
  def link_token
    record = item_record
    record.update!(fields: record.fields.merge("ConsentExpiresAt" => 90.days.from_now.utc.iso8601)) if @body["access_token"].present? && record&.fields&.dig("ConsentExpiresAt").present?
    json("link_token" => "link-sandbox-#{SecureRandom.uuid}", "expiration" => 4.hours.from_now.utc.iso8601)
  end

  def sandbox_public_token
    institution = @body["institution_id"].to_s
    return error(400, "INVALID_INPUT", "INVALID_INSTITUTION", "unknown institution") unless INSTITUTIONS.any? { |id, _| id == institution }

    prefix = institution == "ins_fail" ? "public-sandbox-fail-" : "public-sandbox-"
    json("public_token" => "#{prefix}#{SecureRandom.hex(16)}")
  end

  # X4 — the failing bank's token is refused; any other sandbox token becomes an item
  def exchange
    token = @body["public_token"].to_s
    id = token.delete_prefix("public-sandbox-")
    # Only a token this mock issued (32 hex characters), never the failing bank's
    return error(400, "INVALID_INPUT", "INVALID_PUBLIC_TOKEN", "provided public token is in an invalid format") unless id.match?(ISSUED)

    json("access_token" => "access-sandbox-#{id}", "item_id" => "itm#{id}")
  end

  # The item a request's access token names; a token of another shape is Plaid's INVALID_ACCESS_TOKEN
  def with_item
    id = @body["access_token"].to_s.delete_prefix("access-sandbox-")
    return error(400, "INVALID_INPUT", "INVALID_ACCESS_TOKEN", "invalid access token") unless id.match?(ISSUED)

    yield "itm#{id}"
  end

  def accounts(item_id)
    ACCOUNTS.map do |mask, name, subtype|
      { "account_id" => self.class.account_id(mask, item_id), "mask" => mask, "name" => name, "official_name" => name,
        "type" => "depository", "subtype" => subtype, "balances" => { "iso_currency_code" => "USD" } }
    end
  end

  def item_json(item_id)
    { "item_id" => item_id, "institution_id" => "ins_56", "webhook" => nil, "error" => nil,
      "consent_expiration_time" => item_record&.fields&.dig("ConsentExpiresAt").presence&.then { |t| Time.zone.parse(t.to_s).utc.iso8601 } }
  end

  # Changes since the cursor (Base64 JSON {since, upto, offset}); a cursor without upto starts a new read at "now"
  def transactions_sync(item_id)
    cursor = decode(@body["cursor"])
    since = cursor["since"] ? Time.zone.parse(cursor["since"]) : Time.zone.at(0)
    upto = cursor["upto"] ? Time.zone.parse(cursor["upto"]) : Time.current
    changes = changes_between(since, upto)
    size = (item_record&.fields&.dig("PageSize").presence || @body["count"] || PlaidClient::PAGE_SIZE).to_i.clamp(1, 500)
    offset = cursor["offset"].to_i
    page_number = (offset / size) + 1
    return mutation! if mutate_on?(page_number)

    page = changes[offset, size] || []
    more = offset + size < changes.size
    next_cursor = more ? { "since" => since.iso8601(6), "upto" => upto.iso8601(6), "offset" => offset + size } : { "since" => upto.iso8601(6) }
    # page is [[kind, record]] pairs (not a hash): group them by kind
    by_kind = page.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    json("added" => Array(by_kind[:added]).map { |r| transaction_json(r, item_id) },
         "modified" => Array(by_kind[:modified]).map { |r| transaction_json(r, item_id) },
         "removed" => Array(by_kind[:removed]).map { |r| { "transaction_id" => r.external_id } },
         "next_cursor" => encode(next_cursor), "has_more" => more)
  end

  # [[kind, record]] by id: created in the window → added; edited → modified; deleted (made before it) → removed
  def changes_between(since, upto)
    return [] unless @connection

    IntegrationSimulatedRecord.where(integration_connection_id: @connection.id).of_type("Transaction").order(:id).filter_map do |r|
      created = r.created_at > since && r.created_at <= upto
      if r.deleted_at
        [:removed, r] if r.deleted_at > since && r.deleted_at <= upto && !created
      elsif created
        [:added, r]
      elsif r.updated_at > since && r.updated_at <= upto
        [:modified, r]
      end
    end
  end

  def transaction_json(record, item_id)
    f = record.fields
    counterparty = f["Counterparty"].presence
    { "transaction_id" => record.external_id, "account_id" => self.class.account_id(f["Account"], item_id),
      "amount" => f["Amount"].to_d.to_f, "iso_currency_code" => f["Currency"].presence || "USD",
      "date" => f["Date"].to_s, "authorized_date" => f["Date"].to_s, "name" => f["Description"].to_s.first(60),
      "original_description" => f["Description"], "pending" => ActiveModel::Type::Boolean.new.cast(f["Pending"]) == true,
      "pending_transaction_id" => f["PendingTransactionId"].presence, "payment_channel" => "other",
      "counterparties" => counterparty ? [{ "name" => counterparty, "type" => "financial_institution" }] : [] }
  end

  def mutate_on?(page_number)
    item_record&.fields&.dig("MutateOnPage").to_i == page_number
  end

  # E15 — answered once: the field is cleared, so the restarted read goes through
  def mutation!
    record = item_record
    record.update!(fields: record.fields.except("MutateOnPage"))
    error(400, "TRANSACTIONS_ERROR", PlaidClient::MUTATION, "underlying transaction data changed since last page was fetched")
  end

  def item_record
    return nil unless @connection

    @item_record ||= IntegrationSimulatedRecord.live.where(integration_connection_id: @connection.id).of_type("Item").first
  end

  def verification_key
    return error(400, "INVALID_INPUT", "INVALID_WEBHOOK_VERIFICATION_KEY_ID", "unknown key id") unless @body["key_id"] == KEY_ID

    jwk = JWT::JWK.new(self.class.signing_key, { kid: KEY_ID }).export # public parts only
    json("key" => jwk.transform_keys(&:to_s).merge("alg" => "ES256", "use" => "sig", "created_at" => 1_700_000_000, "expired_at" => nil))
  end

  def fault_response(fault)
    if fault["kind"] == "refused"
      code = item_record&.fields&.dig("RefusalCode").presence || "ITEM_LOGIN_REQUIRED"
      return error(400, "ITEM_ERROR", code, "the login details of this item have changed")
    end

    status, type, code = FAULTS.fetch(fault["kind"], FAULTS["unavailable"])
    error(status, type, code, "simulated #{fault['kind']}")
  end

  def decode(cursor)
    cursor.present? ? JSON.parse(Base64.urlsafe_decode64(cursor.to_s)) : {}
  rescue ArgumentError, JSON::ParserError
    {}
  end

  def encode(hash) = Base64.urlsafe_encode64(hash.to_json, padding: false)

  def json(hash) = [200, { "Content-Type" => "application/json" }, [hash.merge("request_id" => SecureRandom.alphanumeric(15)).to_json]]

  def error(status, type, code, message)
    [status, { "Content-Type" => "application/json" },
     [{ "error_type" => type, "error_code" => code, "error_message" => message, "display_message" => nil,
        "request_id" => SecureRandom.alphanumeric(15) }.to_json]]
  end
end
