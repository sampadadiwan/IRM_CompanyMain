# The Zoho Books connector (accounting-connectors ③): a portfolio company's Zoho Books organisation, connected by an
# admin or by the founder through a connect link, feeding monthly KPIs exactly as Xero does. India first: the region's
# Zoho client is registered in one data centre (accounts.zoho.in by default) with multi-DC on, so a founder in another
# data centre signs in at their own; Zoho names it on the callback (accounts-server) and the token answer names the API
# domain. Both are accepted only from Zoho's own list of hosts (they receive CapHive's client secret and tokens).
# Organisations are listed after sign-in; one is chosen, as with Xero. A daily pass reads the chart of accounts and the
# profit and loss and balance sheet of each of the last three closed months.
class ZohoBooksProvider < IntegrationProvider
  # Zoho's data centres: accounts server and API domain
  ACCOUNTS_HOSTS = %w[accounts.zoho.in accounts.zoho.com accounts.zoho.eu accounts.zoho.com.au accounts.zoho.jp accounts.zohocloud.ca
                      accounts.zoho.sa accounts.zoho.uk].freeze
  API_DOMAINS = %w[www.zohoapis.in www.zohoapis.com www.zohoapis.eu www.zohoapis.com.au www.zohoapis.jp www.zohoapis.ca www.zohoapis.sa
                   www.zohoapis.uk].freeze
  DEFAULT_ACCOUNTS_HOST = "accounts.zoho.in".freeze
  SCOPES = "ZohoBooks.settings.READ,ZohoBooks.accountants.READ,ZohoBooks.reports.READ".freeze

  # Zoho Books' account_type → the standard KPI it suggests (Mapping tab)
  SUGGESTIONS = { "income" => "Revenue", "other_income" => "Revenue", "cost_of_goods_sold" => "COGS", "expense" => "Operating expenses",
                  "other_expense" => "Operating expenses", "bank" => "Cash", "cash" => "Cash" }.freeze
  # Read from the balance sheet: the month's figure is the month-end balance
  BALANCE_TYPES = %w[bank cash].freeze

  # The simulated organisation's chart of accounts: [account_code, account_name, account_type, class, base amount]
  STANDARD_ACCOUNTS = [
    ["4000", "Sales", "income", "Income", 1_190_000], ["4100", "Other Charges", "other_income", "Income", 50_000],
    ["5000", "Cost of Goods Sold", "cost_of_goods_sold", "Expense", 410_000], ["6000", "Salaries and Employee Wages", "expense", "Expense", 320_000],
    ["6100", "Travel Expense", "expense", "Expense", 45_000], ["1000", "HDFC Current Account", "bank", "Asset", 5_800_000]
  ].freeze

  def key = "zoho_books"
  def label = "Zoho Books"
  def description = "Portfolio company books into KPIs"
  def capabilities = %i[pull]
  def owner_types = ["Investor"]
  def pass_interval = 24.hours
  def authorize_host = Rails.application.credentials.dig(:integrations, :zoho_books, :accounts_host).presence_in(ACCOUNTS_HOSTS) || DEFAULT_ACCOUNTS_HOST
  def configured? = client_id.present? && client_secret.present?
  def maps_accounts? = true
  def account_suggestions = SUGGESTIONS
  def chooses_organisation? = true

  def link_redirect_uri
    "#{ENV.fetch('BASE_URL', 'http://localhost:3000').chomp('/')}/integrations/connect/#{key}/callback"
  end

  def authorize_url(state:, redirect_uri: self.redirect_uri)
    "https://#{authorize_host}/oauth/v2/auth?#{URI.encode_www_form(scope: SCOPES, client_id:, response_type: 'code', access_type: 'offline',
                                                                   prompt: 'consent', redirect_uri:, state:)}"
  end

  # Zoho adds the user's data centre: location=in and accounts-server=https://accounts.zoho.in
  def callback_params(params)
    server = params["accounts-server"].to_s
    return {} if server.empty?

    { "accounts_server" => self.class.accounts_server!(server) }
  end

  # @return [String] "https://accounts.zoho.<dc>" — only Zoho's own accounts servers
  def self.accounts_server!(value)
    uri = URI.parse(value.to_s)
    ok = uri.is_a?(URI::HTTPS) && ACCOUNTS_HOSTS.include?(uri.host) && uri.port == 443 && uri.userinfo.nil? && uri.path.to_s.in?(["", "/"])
    raise IntegrationProvider::Rejected.new("accounts server #{value.to_s.truncate(60)}", plain: "Zoho sent an unexpected sign-in server") unless ok

    "https://#{uri.host}"
  rescue URI::InvalidURIError
    raise IntegrationProvider::Rejected.new("accounts server", plain: "Zoho sent an unexpected sign-in server")
  end

  # @return [String] "https://www.zohoapis.<dc>" — only Zoho's own API domains
  def self.api_domain!(value)
    uri = URI.parse(value.to_s)
    ok = uri.is_a?(URI::HTTPS) && API_DOMAINS.include?(uri.host) && uri.port == 443 && uri.userinfo.nil? && uri.path.to_s.in?(["", "/"])
    raise IntegrationProvider::Rejected.new("api domain #{value.to_s.truncate(60)}", plain: "Zoho sent an unexpected API address") unless ok

    "https://#{uri.host}"
  rescue URI::InvalidURIError
    raise IntegrationProvider::Rejected.new("api domain", plain: "Zoho sent an unexpected API address")
  end

  def simulated_callback_params(**) = { "location" => "in", "accounts-server" => "https://#{DEFAULT_ACCOUNTS_HOST}" }

  def simulated_connection_name = "Zoho Books · Simulated Zoho organisation (simulated)"
  def simulated_default_choice = { "organisations" => 1 }

  def simulated_consent_choices
    [{ "label" => "One organisation", "value" => "one", "choice" => { "organisations" => 1 } },
     { "label" => "Two organisations (to try choosing)", "value" => "two", "choice" => { "organisations" => 2 } }]
  end

  def simulated_consent_text
    { request: "CapHive is requesting read access to Zoho Books (settings, accountant and reports) for your simulated organisation.",
      detail: "CapHive will read the chart of accounts, monthly profit and loss and bank balances. It never changes your books.",
      prompt: "Organisations this sign-in can see" }
  end

  # The organisation, its chart of accounts, and the last three closed months plus the current one
  def simulated_dynamic_seed(connection)
    rows = [{ "record_type" => "Organization", "external_id" => connection.external_account_id.to_s,
              "fields" => { "name" => connection.external_account_name.to_s, "currency_code" => connection.entity.currency.presence || "INR" } }]
    months = IntegrationBooks.simulated_months
    STANDARD_ACCOUNTS.each_with_index do |(code, name, type, _klass, base), i|
      rows << { "record_type" => "Account", "external_id" => (460_000_000_000_100 + i).to_s,
                "fields" => { "account_code" => code, "account_name" => name, "account_type" => type } }
      months.each_with_index do |month, m|
        rows << { "record_type" => "MonthlyAmount",
                  "fields" => { "account_code" => code, "Month" => month.strftime("%Y-%m"), "Amount" => IntegrationBooks.simulated_amount(base, m, i).to_s } }
      end
    end
    rows
  end

  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri:)
  end

  # @return [Grant] — settings carry the organisations the sign-in can see; one is chosen (IntegrationOrganisationChoice)
  def exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri: nil)
    server = extra.to_h.stringify_keys["accounts_server"].presence || "https://#{simulated ? DEFAULT_ACCOUNTS_HOST : authorize_host}"
    server = self.class.accounts_server!(server)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, server, grant_type: "authorization_code", code:, redirect_uri: redirect_uri || self.redirect_uri)
    api_domain = self.class.api_domain!(json["api_domain"])
    session = Struct.new(:access_token) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    orgs = ZohoBooksClient.new(http:, session: session.new(json["access_token"]), api_domain:, organization_id: nil).organizations
    tenants = orgs.map do |org|
      { "id" => org["organization_id"].to_s, "tenant_id" => org["organization_id"].to_s, "name" => org["name"].to_s.first(255),
        "currency" => org["currency_code"].to_s.first(3) }
    end
    raise IntegrationProvider::Rejected, "Zoho Books returned no organisation" if tenants.empty?

    settings = { "granted_scopes" => SCOPES.split(","), "tenants" => tenants, "accounts_server" => server, "api_domain" => api_domain }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] },
              expires_at: Time.current + json["expires_in"].to_i.seconds, external_account_id: nil, external_account_name: nil, name: label, settings:)
  end

  def grant_for(grant, tenant, owner)
    simulated = grant.settings["simulated"] == true
    Grant.new(credentials: grant.credentials, expires_at: grant.expires_at, external_account_id: tenant["tenant_id"],
              external_account_name: tenant["name"], name: "Zoho Books · #{owner.investor_name}#{' (simulated)' if simulated}".truncate(100),
              settings: grant.settings.except("tenants").merge("currency_code" => tenant["currency"]))
  end

  # Zoho doesn't rotate the refresh token: the answer has a new access token only (IntegrationOauthSession keeps the old one)
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, server_of(connection), **params)
  end

  def revoke(connection)
    token = connection.credentials_hash["refresh_token"]
    return true if token.blank?

    http_for(connection).post("#{server_of(connection)}/oauth/v2/token/revoke?#{URI.encode_www_form(token:)}", nil)
    true
  end

  def client(connection)
    ZohoBooksClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self),
                        api_domain: self.class.api_domain!(connection.settings_hash["api_domain"]), organization_id: connection.external_account_id)
  end

  # The last three closed months: the chart of accounts, then each month's profit and loss and month-end balance sheet
  # (Zoho's reports are for one period, so one call each), totals per mapped KPI, one KPI sheet through the KPI import
  def sync_pass(connection, run)
    months = IntegrationBooks.closed_months
    api = client(connection)
    accounts = api.accounts.map { |a| common_account(a) }
    bank_ids = accounts.select { |a| BALANCE_TYPES.include?(a["Type"]) }.to_set { |a| a["AccountID"] }
    totals = {}
    months.each do |month|
      pl = ZohoBooksReportParser.totals(api.profit_and_loss(from: month, to: month.end_of_month), "profit_and_loss")
      bs = ZohoBooksReportParser.totals(api.balance_sheet(date: month.end_of_month), "balance_sheet").slice(*bank_ids)
      pl.merge(bs).each { |id, amount| (totals[id] ||= {})[month] = amount }
    end
    IntegrationBooks.finish_pass!(connection, run, accounts:, totals:, months:)
  end

  # Zoho's account → the common shape the Mapping tab keeps
  def common_account(account)
    { "AccountID" => account["account_id"].to_s, "Code" => account["account_code"].presence, "Name" => account["account_name"],
      "Type" => account["account_type"], "Class" => nil }
  end

  private

  def server_of(connection) = self.class.accounts_server!(connection.settings_hash["accounts_server"].presence || "https://#{DEFAULT_ACCOUNTS_HOST}")

  # Zoho answers token errors with HTTP 200 and {"error": "invalid_code"}
  def post_token(http, simulated, server, **params)
    id, secret = credentials_for(simulated)
    response = http.post("#{server}/oauth/v2/token", URI.encode_www_form(params.merge(client_id: id, client_secret: secret)),
                         "Content-Type" => "application/x-www-form-urlencoded", "Accept" => "application/json")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500

    raise IntegrationProvider::Refused.new(json["error"].to_s, plain: "Zoho Books refused CapHive's access")
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Zoho sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def credentials_for(simulated) = simulated ? [ZohoBooksMockApi::CLIENT_ID, ZohoBooksMockApi::CLIENT_SECRET] : [client_id, client_secret]

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :zoho_books, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :zoho_books, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
