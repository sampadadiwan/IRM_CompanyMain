# The QuickBooks Online connector (accounting-connectors ②): a portfolio company's QuickBooks company, connected by
# an admin or by the founder through a connect link, feeding monthly KPIs exactly as Xero does. Intuit's sign-in
# returns the company (realmId) on the callback, so there is nothing to choose; it is checked with a CompanyInfo call
# before anything is saved. A daily pass reads the chart of accounts and the ProfitAndLoss and BalanceSheet reports
# by month for the last three closed months. Real and simulated connections run this same code.
class QuickbooksProvider < IntegrationProvider
  AUTHORIZE_HOST = "appcenter.intuit.com".freeze
  TOKEN_URL = "https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer".freeze
  REVOKE_URL = "https://developer.api.intuit.com/v2/oauth2/tokens/revoke".freeze
  SCOPES = "com.intuit.quickbooks.accounting".freeze
  # Intuit's two API hosts; which one a region uses is set in its credentials (integrations.quickbooks.environment)
  API_HOSTS = { "production" => "quickbooks.api.intuit.com", "sandbox" => "sandbox-quickbooks.api.intuit.com" }.freeze
  REALM = /\A\d{1,20}\z/

  # QuickBooks' AccountType → the standard KPI it suggests (Mapping tab)
  SUGGESTIONS = { "Income" => "Revenue", "Other Income" => "Revenue", "Cost of Goods Sold" => "COGS", "Expense" => "Operating expenses",
                  "Other Expense" => "Operating expenses", "Bank" => "Cash" }.freeze
  # Read from the balance sheet: the month's figure is the month-end balance
  BALANCE_TYPES = %w[Bank].freeze

  # The simulated company's chart of accounts: [AcctNum, Name, AccountType, Classification, base amount]
  STANDARD_ACCOUNTS = [
    ["4000", "Sales", "Income", "Revenue", 1_190_000], ["4100", "Other income", "Other Income", "Revenue", 50_000],
    ["5000", "Cost of goods sold", "Cost of Goods Sold", "Expense", 410_000], ["6000", "Payroll expenses", "Expense", "Expense", 320_000],
    ["6100", "Travel", "Expense", "Expense", 45_000], ["1000", "Checking", "Bank", "Asset", 5_800_000]
  ].freeze

  def key = "quickbooks"
  def label = "QuickBooks Online"
  def vendor_name = "QuickBooks"
  def organisation_word = "company"
  def description = "Portfolio company books into KPIs"
  def capabilities = %i[pull]
  def owner_types = ["Investor"]
  def pass_interval = 24.hours
  def authorize_host = AUTHORIZE_HOST
  def configured? = client_id.present? && client_secret.present?
  def maps_accounts? = true
  def account_suggestions = SUGGESTIONS

  # The sign-in names one company (realmId): it goes through the organisation step with a single choice, so the
  # "already connected to another company" and reconnect-to-the-same-company checks are Xero's
  def chooses_organisation? = true

  def link_redirect_uri
    "#{ENV.fetch('BASE_URL', 'http://localhost:3000').chomp('/')}/integrations/connect/#{key}/callback"
  end

  def authorize_url(state:, redirect_uri: self.redirect_uri)
    "https://#{AUTHORIZE_HOST}/connect/oauth2?#{URI.encode_www_form(client_id:, response_type: 'code', scope: SCOPES, redirect_uri:, state:)}"
  end

  # Intuit adds realmId (the company) to the callback; only digits are accepted (it becomes part of API paths)
  def callback_params(params)
    realm = params["realmId"].to_s
    return {} if realm.empty?
    raise IntegrationProvider::Rejected.new("bad realmId", plain: "QuickBooks sent an unexpected company id") unless realm.match?(REALM)

    { "realm_id" => realm }
  end

  def simulated_callback_params(entity_id:, choice:)
    { "realmId" => QuickbooksMockApi.realm_id(entity_id, choice.to_h["company"].to_i) }
  end

  def simulated_connection_name = "QuickBooks Online · Simulated QuickBooks company (simulated)"
  def simulated_default_choice = { "company" => 0 }

  def simulated_consent_choices
    QuickbooksMockApi::COMPANY_NAMES.each_with_index.map do |name, i|
      { "label" => name, "value" => "company_#{i}", "choice" => { "company" => i } }
    end
  end

  def simulated_consent_text
    { request: "CapHive would like to connect to your simulated QuickBooks company (Accounting).",
      detail: "CapHive will read the chart of accounts and monthly profit and loss and bank balances. It never changes your books.",
      prompt: "Company" }
  end

  # The company, its chart of accounts, and the last three closed months plus the current one
  def simulated_dynamic_seed(connection)
    rows = [{ "record_type" => "Company", "external_id" => connection.external_account_id.to_s,
              "fields" => { "CompanyName" => connection.external_account_name.to_s, "Country" => "IN",
                            "Currency" => connection.entity.currency.presence || "INR" } }]
    months = IntegrationBooks.simulated_months
    STANDARD_ACCOUNTS.each_with_index do |(num, name, type, klass, base), i|
      rows << { "record_type" => "Account", "external_id" => (i + 1).to_s,
                "fields" => { "AcctNum" => num, "Name" => name, "AccountType" => type, "Classification" => klass } }
      months.each_with_index do |month, m|
        rows << { "record_type" => "MonthlyAmount",
                  "fields" => { "AcctNum" => num, "Month" => month.strftime("%Y-%m"), "Amount" => IntegrationBooks.simulated_amount(base, m, i).to_s } }
      end
    end
    rows
  end

  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri:)
  end

  # @return [Grant] with one "tenant" (the realm); the connection is made by IntegrationOrganisationChoice
  def exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri: nil)
    realm = extra.to_h.stringify_keys["realm_id"].to_s
    raise IntegrationProvider::Rejected.new("no realmId", plain: "QuickBooks didn't say which company") unless realm.match?(REALM)

    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri: redirect_uri || self.redirect_uri)
    host = simulated ? API_HOSTS["production"] : api_host
    session = Struct.new(:access_token) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    info = QuickbooksClient.new(http:, session: session.new(json["access_token"]), realm_id: realm, host:).company_info
    name = info["CompanyName"].to_s.first(255).presence || "QuickBooks company #{realm}"
    settings = { "granted_scopes" => [SCOPES], "tenants" => [{ "id" => realm, "tenant_id" => realm, "name" => name }], "api_host" => host }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] },
              expires_at: Time.current + json["expires_in"].to_i.seconds, external_account_id: nil, external_account_name: nil,
              name: label, settings:)
  end

  def grant_for(grant, tenant, owner)
    simulated = grant.settings["simulated"] == true
    Grant.new(credentials: grant.credentials, expires_at: grant.expires_at, external_account_id: tenant["tenant_id"],
              external_account_name: tenant["name"], name: "QuickBooks · #{owner.investor_name}#{' (simulated)' if simulated}".truncate(100),
              settings: grant.settings.except("tenants"))
  end

  # IntegrationOauthSession renews with this; Intuit rotates the refresh token from time to time (stored when sent)
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, **params)
  end

  def revoke(connection)
    token = connection.credentials_hash["refresh_token"]
    return true if token.blank?

    id, secret = credentials_for(connection.simulated?)
    http_for(connection).post(REVOKE_URL, { token: }.to_json, "Authorization" => basic(id, secret), "Content-Type" => "application/json",
                                                              "Accept" => "application/json")
    true
  end

  def client(connection)
    QuickbooksClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self), realm_id: connection.external_account_id,
                         host: connection.settings_hash["api_host"].presence || API_HOSTS["production"])
  end

  # The last three closed months: Accounts, ProfitAndLoss and BalanceSheet by month (3 reads), totals per mapped KPI,
  # one KPI sheet through the KPI import
  def sync_pass(connection, run)
    months = IntegrationBooks.closed_months
    api = client(connection)
    accounts = api.accounts.map { |a| common_account(a) }
    from = months.min
    to = months.max.end_of_month
    pl = QuickbooksReportParser.totals(api.profit_and_loss(from:, to:))
    bank_ids = accounts.select { |a| BALANCE_TYPES.include?(a["Type"]) }.to_set { |a| a["AccountID"] }
    bs = QuickbooksReportParser.totals(api.balance_sheet(from:, to:)).slice(*bank_ids)
    IntegrationBooks.finish_pass!(connection, run, accounts:, totals: pl.merge(bs), months:)
  end

  # QuickBooks' Account → the common shape the Mapping tab keeps (sub-accounts by their full name)
  def common_account(account)
    { "AccountID" => account["Id"].to_s, "Code" => account["AcctNum"], "Name" => account["FullyQualifiedName"].presence || account["Name"],
      "Type" => account["AccountType"], "Class" => account["Classification"] }
  end

  private

  def post_token(http, simulated, **params)
    id, secret = credentials_for(simulated)
    response = http.post(TOKEN_URL, URI.encode_www_form(params), "Authorization" => basic(id, secret), "Accept" => "application/json",
                                                                 "Content-Type" => "application/x-www-form-urlencoded")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500

    raise IntegrationProvider::Refused.new(json["error"].to_s, plain: "QuickBooks refused CapHive's access")
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "QuickBooks sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def api_host
    API_HOSTS.fetch(Rails.application.credentials.dig(:integrations, :quickbooks, :environment).to_s.presence || "production", API_HOSTS["production"])
  end

  def credentials_for(simulated) = simulated ? [QuickbooksMockApi::CLIENT_ID, QuickbooksMockApi::CLIENT_SECRET] : [client_id, client_secret]
  def basic(id, secret) = "Basic #{Base64.strict_encode64("#{id}:#{secret}")}"

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :quickbooks, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :quickbooks, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
