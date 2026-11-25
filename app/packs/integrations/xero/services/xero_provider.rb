# The Xero connector (xero-connector cards ②④⑥): a portfolio company's organisation, connected by an
# admin or by the founder through a connect link; organisations listed after sign-in (one is chosen);
# a daily fetch of the last three closed months into KPIs (phase 2). Real and simulated connections run
# this same code; only the HTTP connection differs.
class XeroProvider < IntegrationProvider
  AUTHORIZE_HOST = "login.xero.com".freeze
  SCOPES = "openid profile email accounting.reports.read accounting.settings.read offline_access".freeze
  STANDARD_ACCOUNTS = [
    ["200", "Sales", "REVENUE", "REVENUE", 1_190_000], ["260", "Other revenue", "OTHERINCOME", "REVENUE", 50_000],
    ["310", "Cost of goods sold", "DIRECTCOSTS", "EXPENSE", 410_000], ["477", "Wages and salaries", "EXPENSE", "EXPENSE", 320_000],
    ["493", "Travel", "EXPENSE", "EXPENSE", 45_000], ["090", "Business bank account", "BANK", "ASSET", 5_800_000]
  ].freeze

  def key = "xero"
  def label = "Xero"
  def description = "Portfolio company books into KPIs"
  MONTHS = 3
  DAY_LIMIT_LOW = 0.10

  def capabilities = %i[pull]
  def owner_types = ["Investor"]
  def pass_interval = 24.hours
  def authorize_host = AUTHORIZE_HOST
  def configured? = client_id.present? && client_secret.present?

  # Xero lists the organisations a sign-in can see; one is chosen per connection (D4)
  def chooses_organisation? = true
  def account_suggestions = IntegrationAccountMapping::SUGGESTIONS
  # Also the fund-books connector's (XeroLedgerProvider)
  def vendor_name = "Xero"

  # Its accounts are mapped to the company's KPIs on the connection's Mapping tab (⑤)
  def maps_accounts? = true

  # Connect links (D3): the founder's return address, registered with Xero beside the admin one
  def link_redirect_uri
    "#{ENV.fetch('BASE_URL', 'http://localhost:3000').chomp('/')}/integrations/connect/#{key}/callback"
  end

  def authorize_url(state:, redirect_uri: self.redirect_uri)
    "https://#{AUTHORIZE_HOST}/identity/connect/authorize?#{URI.encode_www_form(response_type: 'code', client_id:, redirect_uri:, scope: SCOPES, state:)}"
  end

  def simulated_connection_name = "Xero · Simulated Xero organisation (simulated)"
  def simulated_default_choice = { "organisations" => 1 }

  def simulated_consent_choices
    [{ "label" => "One organisation", "value" => "one", "choice" => { "organisations" => 1 } },
     { "label" => "Two organisations (to try choosing)", "value" => "two", "choice" => { "organisations" => 2 } }]
  end

  def simulated_consent_text
    { request: "CapHive is requesting read access to your simulated Xero organisation's reports and chart of accounts.",
      detail: "CapHive will read monthly profit and loss and bank balances. It never changes your books.",
      prompt: "Organisations this sign-in can see" }
  end

  # The organisation, a chart of accounts, and the last three closed months plus the current one
  def simulated_dynamic_seed(connection)
    today = Time.zone.today
    months = (0..3).map { |i| (today << i).beginning_of_month }
    rows = [{ "record_type" => "Organisation", "external_id" => connection.external_account_id,
              "fields" => { "Name" => connection.external_account_name.to_s, "BaseCurrency" => connection.entity.currency.presence || "INR" } }]
    STANDARD_ACCOUNTS.each_with_index do |(code, name, type, klass, base), i|
      rows << { "record_type" => "Account", "external_id" => Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "acct-#{connection.id}-#{code}"),
                "fields" => { "Code" => code, "Name" => name, "Type" => type, "Class" => klass } }
      months.each_with_index do |month, m|
        rows << { "record_type" => "MonthlyAmount", "fields" => { "AccountCode" => code, "Month" => month.strftime("%Y-%m"),
                                                                  "Amount" => (base * (1 - (0.04 * m)) * (1 + (0.01 * i))).round(2).to_s } }
      end
    end
    rows
  end

  # @return [Grant] — settings carry the organisations this sign-in can see ("tenants"); the connection is
  # made after one is chosen (IntegrationOrganisationChoice)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:)
    tenants = organisations(http, json["access_token"])
    raise IntegrationProvider::Rejected, "Xero returned no organisation" if tenants.empty?

    settings = { "granted_scopes" => json["scope"].to_s.split, "tenants" => tenants }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] },
              expires_at: Time.current + json["expires_in"].to_i.seconds, external_account_id: nil, external_account_name: nil,
              name: "Xero", settings:)
  end

  # GET /connections — organisations only (Xero also lists practices)
  def organisations(http, access_token)
    response = http.get("https://api.xero.com/connections", nil, "Authorization" => "Bearer #{access_token}", "Accept" => "application/json")
    raise IntegrationProvider::Refused.new("HTTP #{response.status}", plain: "Xero refused CapHive's access") unless response.status == 200

    JSON.parse(response.body.to_s).select { |t| t["tenantType"] == "ORGANISATION" }.map do |t|
      { "id" => t["id"], "tenant_id" => t["tenantId"], "name" => t["tenantName"].to_s.first(255) }
    end
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Xero sent an unreadable answer"
  end

  # The grant for the chosen organisation (D1, D4)
  def grant_for(grant, tenant, owner)
    simulated = grant.settings["simulated"] == true
    Grant.new(credentials: grant.credentials, expires_at: grant.expires_at, external_account_id: tenant["tenant_id"],
              external_account_name: tenant["name"], name: "Xero · #{owner.investor_name}#{' (simulated)' if simulated}".truncate(100),
              settings: grant.settings.except("tenants").merge("xero_connection_id" => tenant["id"]))
  end

  # Used by IntegrationOauthSession to renew (E14, X9)
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, **params)
  end

  def revoke(connection)
    token = connection.credentials_hash["refresh_token"]
    return true if token.blank?

    id, secret = credentials_for(connection.simulated?)
    http_for(connection).post("https://identity.xero.com/connect/revocation", URI.encode_www_form(token:),
                              "Authorization" => basic(id, secret), "Content-Type" => "application/x-www-form-urlencoded")
    true
  end

  def client(connection)
    XeroClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self), tenant_id: connection.external_account_id)
  end

  # ⑥ D10 — the last three closed months: Accounts, P&L and Balance sheet (3 calls), totals per mapped KPI,
  # sent as one KPI sheet through the existing KPI import (⑦). Worked examples H7, H8, E8, E12, E13, E16.
  def sync_pass(connection, run)
    guard_day_limit!(connection)
    months = (1..MONTHS).map { |i| (Time.zone.today << i).beginning_of_month } # E8 — never the current month
    api = client(connection)
    accounts = api.accounts
    pl = XeroReportParser.totals(api.profit_and_loss(months.first, periods: MONTHS - 1))
    bank_ids = accounts.select { |a| IntegrationAccountMapping::BALANCE_TYPES.include?(a["Type"]) }.to_set { |a| a["AccountID"] }
    bs = XeroReportParser.totals(api.balance_sheet(months.first.end_of_month, periods: MONTHS - 1)).slice(*bank_ids)
    store_day_remaining(connection, api)
    totals = pl.merge(bs)
    IntegrationAccountMapping.upsert_seen!(connection, accounts, latest: totals.transform_values { |m| m[months.first] }.compact,
                                                                 period: months.first)
    result = IntegrationKpiSheet.import!(connection, IntegrationAccountMapping.kpi_totals(connection, totals, months))
    run.update_columns(subject_type: "ImportUpload", subject_id: result[:import_upload].id) if result[:import_upload]
    { read: months.size, written: result[:written], skipped: result[:skipped], failed: 0 }
  end

  private

  # E16 — skip while under 10% of the day's calls are left (from the last answer's X-DayLimit-Remaining)
  def guard_day_limit!(connection)
    left = connection.settings_hash["day_remaining"]
    return if left.nil? || connection.settings_hash["day_remaining_on"] != Time.zone.today.iso8601

    share = left.to_f / XeroClient::DAY_LIMIT
    return if share >= DAY_LIMIT_LOW

    raise IntegrationProvider::Skip.new("day limit", plain: "Xero API limit low (#{(share * 100).round}% left)")
  end

  def store_day_remaining(connection, api)
    return unless api.day_remaining

    connection.reload.update_columns(settings: connection.settings_hash.merge("day_remaining" => api.day_remaining,
                                                                              "day_remaining_on" => Time.zone.today.iso8601),
                                     updated_at: Time.current)
  end

  def post_token(http, simulated, **params)
    id, secret = credentials_for(simulated)
    response = http.post("https://identity.xero.com/connect/token", URI.encode_www_form(params),
                         "Authorization" => basic(id, secret), "Content-Type" => "application/x-www-form-urlencoded")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500

    raise IntegrationProvider::Refused.new(json["error"].to_s, plain: "Xero refused CapHive's access") # X9
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Xero sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def credentials_for(simulated) = simulated ? [XeroMockApi::CLIENT_ID, XeroMockApi::CLIENT_SECRET] : [client_id, client_secret]
  def basic(id, secret) = "Basic #{Base64.strict_encode64("#{id}:#{secret}")}"

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :xero, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :xero, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
