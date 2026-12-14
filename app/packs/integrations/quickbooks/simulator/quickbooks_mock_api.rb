# QuickBooks Online's API, mocked in process for simulated connections (accounting-connectors ②, the
# integration-simulated-systems pattern). Only what QuickbooksClient and QuickbooksProvider call, with Intuit's URLs,
# JSON and Fault bodies. Hosts: oauth.platform.intuit.com (tokens), developer.api.intuit.com (revoke) and the two
# Accounting API hosts. Reports are computed from the simulator's MonthlyAmount records; a Bank account's amount is
# its month-end balance.
class QuickbooksMockApi
  OAUTH = "oauth.platform.intuit.com".freeze
  DEVELOPER = "developer.api.intuit.com".freeze
  API_HOSTS = QuickbooksProvider::API_HOSTS.values.freeze
  HOSTS = ([OAUTH, DEVELOPER] + API_HOSTS).freeze
  CLIENT_ID = "simulated-quickbooks-client".freeze
  CLIENT_SECRET = "simulated-quickbooks-secret".freeze
  COMPANY_NAMES = ["Simulated QuickBooks company", "Simulated QuickBooks company 2"].freeze
  # ProfitAndLoss sections in Intuit's order: [group, title, account types]
  PL_SECTIONS = [["Income", "Income", ["Income"]], ["COGS", "Cost of Goods Sold", ["Cost of Goods Sold"]],
                 ["Expenses", "Expenses", ["Expense"]], ["OtherIncome", "Other Income", ["Other Income"]],
                 ["OtherExpenses", "Other Expenses", ["Other Expense"]]].freeze

  def hosts = HOSTS

  def consent_key = "quickbooks"

  # Deterministic realm ids: the same firm always sees the same simulated companies
  def self.realm_id(entity_id, index) = format("9130%012d", (entity_id.to_i * 10) + index.to_i.clamp(0, COMPANY_NAMES.size - 1))

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    @entity_id = env["integrations.entity_id"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(request, fault)
    end

    route(request)
  end

  private

  def route(request)
    case [request.host, request.request_method, request.path]
    in [OAUTH, "POST", "/oauth2/v1/tokens/bearer"] then token(request)
    in [DEVELOPER, "POST", "/v2/oauth2/tokens/revoke"] then [200, { "Content-Type" => "application/json" }, [""]]
    in [String => host, "GET", %r{\A/v3/company/(?<realm>\d+)/(?<what>companyinfo/\d+|query|reports/ProfitAndLoss|reports/BalanceSheet)\z}] if API_HOSTS.include?(host)
      match = request.path.match(%r{\A/v3/company/(?<realm>\d+)/(?<what>.+)\z})
      api(request, match[:realm], match[:what])
    else fault(404, "ResourceNotFound", "message=ResourceNotFound; errorCode=610", "The requested resource does not exist", "610")
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    id, secret = Base64.decode64(request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Basic ")).split(":", 2)
    return oauth_error(401, "invalid_client") unless id == CLIENT_ID && secret == CLIENT_SECRET

    params = request.POST
    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!(consent_key, params["code"].to_s)
      return oauth_error(400, "invalid_grant") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      company = payload.dig("choice", "company").to_i.clamp(0, COMPANY_NAMES.size - 1)
      issued(access: "qbsim.#{payload['entity_id']}.#{company}.#{SecureRandom.alphanumeric(40)}")
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error(400, "invalid_grant") unless live.present? && ActiveSupport::SecurityUtils.secure_compare(params["refresh_token"].to_s, live)
      return oauth_error(400, "invalid_grant") if @connection.settings_hash["simulated_refresh_revoked"] == true

      issued(access: "qbsim.#{@connection.entity_id}.0.#{SecureRandom.alphanumeric(40)}")
    else oauth_error(400, "unsupported_grant_type")
    end
  end

  def issued(access:)
    json(200, token_type: "bearer", expires_in: 3600, refresh_token: "AB11#{SecureRandom.alphanumeric(60)}", x_refresh_token_expires_in: 8_726_400,
              access_token: access)
  end

  # ── Accounting API ──────────────────────────────────────────────────────────────────────────────

  def api(request, realm, what)
    token = bearer(request)
    return signin_company_info(token, realm) if @connection.nil? && what.start_with?("companyinfo/")
    return unauthorized unless live?(token)
    return forbidden unless realm == @connection.external_account_id.to_s

    case what
    when %r{\Acompanyinfo/} then json(200, CompanyInfo: company_info_json(realm, company_name), time: now)
    when "query" then query(request.params["query"].to_s)
    when "reports/ProfitAndLoss" then profit_and_loss(request.params)
    else balance_sheet(request.params)
    end
  end

  # During sign-in there is no connection yet: the token says which firm and company it was granted for
  def signin_company_info(token, realm)
    prefix, entity, company, = token.split(".")
    return unauthorized unless prefix == "qbsim" && entity.to_i == @entity_id.to_i
    return forbidden unless realm == self.class.realm_id(entity, company)

    json(200, CompanyInfo: company_info_json(realm, COMPANY_NAMES[company.to_i.clamp(0, COMPANY_NAMES.size - 1)]), time: now)
  end

  def company_info_json(realm, name)
    { CompanyName: name, LegalName: name, Country: "IN", Email: { Address: "accounts@example.com" }, domain: "QBO", sparse: false, Id: "1",
      SyncToken: "0", MetaData: { CreateTime: "2024-04-01T10:00:00-07:00" }, CompanyAddr: { City: "Bengaluru", Country: "IN" },
      NameValue: [{ Name: "CompanyType", Value: "Other" }], realm: }
  end

  def company_name
    store.of_type("Company").first&.fields&.dig("CompanyName").presence || @connection.external_account_name.to_s
  end

  # Only what QuickbooksClient asks: SELECT * FROM Account … STARTPOSITION n MAXRESULTS m
  def query(text)
    supported = text.match?(/\ASELECT \* FROM Account\b/i)
    return fault(400, "ValidationFault", "QueryParserError: Encountered \"#{text.split.first(3).join(' ')}\"", "Unsupported query", "4000") unless supported

    start = text[/STARTPOSITION (\d+)/i, 1].to_i.clamp(1, 1_000_000)
    max = text[/MAXRESULTS (\d+)/i, 1].to_i.clamp(1, 1000)
    max = 100 if text[/MAXRESULTS/i].nil?
    page = accounts.drop(start - 1).first(max)
    return json(200, QueryResponse: {}, time: now) if page.empty?

    json(200, QueryResponse: { Account: page.map { |a| account_json(a) }, startPosition: start, maxResults: page.size }, time: now)
  end

  def accounts = store.of_type("Account").order(:id).to_a

  def account_json(account)
    f = account.fields
    { Name: f["Name"], SubAccount: false, FullyQualifiedName: f["Name"], Active: true, Classification: f["Classification"],
      AccountType: f["AccountType"], AccountSubType: f["AccountType"].to_s.delete(" "), AcctNum: f["AcctNum"], CurrentBalance: 0,
      CurrencyRef: { value: currency, name: currency }, domain: "QBO", sparse: false, Id: account.external_id, SyncToken: "0",
      MetaData: { CreateTime: account.created_at.iso8601, LastUpdatedTime: account.updated_at.iso8601 } }
  end

  def currency = store.of_type("Company").first&.fields&.dig("Currency").presence || "INR"

  def months(params)
    from = Date.iso8601(params["start_date"].to_s).beginning_of_month
    to = Date.iso8601(params["end_date"].to_s).beginning_of_month
    return nil if to < from

    list = []
    month = from
    while month <= to && list.size < 24
      list << month
      month = month.next_month
    end
    list
  rescue Date::Error
    nil
  end

  def amounts
    @amounts ||= store.of_type("MonthlyAmount").to_a.to_h do |row|
      [[row.fields["AcctNum"], row.fields["Month"]], BigDecimal(row.fields["Amount"].to_s)]
    end
  end

  def profit_and_loss(params)
    cols = months(params)
    return fault(400, "ValidationFault", "Invalid date", "start_date and end_date must be dates (yyyy-MM-dd)", "2020") unless cols

    sections = PL_SECTIONS.filter_map do |group, title, types|
      accts = accounts.select { |a| types.include?(a.fields["AccountType"]) }
      section(group, title, accts, cols) if accts.any?
    end
    report("ProfitAndLoss", params, cols, sections)
  end

  def balance_sheet(params)
    cols = months(params)
    return fault(400, "ValidationFault", "Invalid date", "start_date and end_date must be dates (yyyy-MM-dd)", "2020") unless cols

    bank = section("BankAccounts", "Bank Accounts", accounts.select { |a| a.fields["AccountType"] == "Bank" }, cols)
    current = { Header: { ColData: [{ value: "Current Assets" }] + blank(cols) }, Rows: { Row: [bank] },
                Summary: { ColData: [{ value: "Total Current Assets" }] + bank[:Summary][:ColData].drop(1) }, type: "Section", group: "CurrentAssets" }
    assets = { Header: { ColData: [{ value: "ASSETS" }] + blank(cols) }, Rows: { Row: [current] },
               Summary: { ColData: [{ value: "TOTAL ASSETS" }] + bank[:Summary][:ColData].drop(1) }, type: "Section", group: "TotalAssets" }
    report("BalanceSheet", params, cols, [assets])
  end

  def blank(cols) = Array.new(cols.size + 1) { { value: "" } }

  def section(group, title, accts, cols)
    rows = accts.map do |a|
      values = cols.map { |m| money(amounts.fetch([a.fields["AcctNum"], m.strftime("%Y-%m")], 0)) }
      total = money(cols.sum { |m| amounts.fetch([a.fields["AcctNum"], m.strftime("%Y-%m")], 0) })
      { ColData: [{ value: a.fields["Name"], id: a.external_id }] + values.map { |v| { value: v } } + [{ value: total }], type: "Data" }
    end
    sums = cols.map { |m| accts.sum { |a| amounts.fetch([a.fields["AcctNum"], m.strftime("%Y-%m")], 0) } }
    { Header: { ColData: [{ value: title }] + blank(cols) }, Rows: { Row: rows },
      Summary: { ColData: [{ value: "Total #{title}" }] + sums.map { |s| { value: money(s) } } + [{ value: money(sums.sum) }] },
      type: "Section", group: }
  end

  def money(value) = value.to_d.zero? ? "" : format("%.2f", value)

  def report(name, params, cols, sections)
    columns = [{ ColTitle: "", ColType: "Account", MetaData: [{ Name: "ColKey", Value: "account" }] }] +
              cols.map do |m|
                { ColTitle: m.strftime("%b %Y"), ColType: "Money",
                  MetaData: [{ Name: "StartDate", Value: m.iso8601 }, { Name: "EndDate", Value: m.end_of_month.iso8601 }, { Name: "ColKey", Value: m.strftime("%b %Y") }] }
              end + [{ ColTitle: "Total", ColType: "Money", MetaData: [{ Name: "ColKey", Value: "total" }] }]
    header = { Time: now, ReportName: name, ReportBasis: "Accrual", StartPeriod: params["start_date"], EndPeriod: params["end_date"],
               SummarizeColumnsBy: "Month", Currency: currency, Option: [{ Name: "AccountingStandard", Value: "GAAP" }, { Name: "NoReportData", Value: "false" }] }
    json(200, Header: header, Columns: { Column: columns }, Rows: { Row: sections })
  end

  # ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

  def store = @connection.integration_simulated_records.live
  def bearer(request) = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
  def now = Time.current.iso8601

  # The connection's current token, unless a tester expired it
  def live?(token)
    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && ActiveSupport::SecurityUtils.secure_compare(token, live) && !(expired.present? && ActiveSupport::SecurityUtils.secure_compare(token, expired))
  end

  def unauthorized
    fault(401, "AUTHENTICATION", "message=AuthenticationFailed; errorCode=003200; statusCode=401", "Token expired: #{SecureRandom.hex(8)}", "3200")
  end

  def forbidden
    fault(403, "AUTHORIZATION", "message=ApplicationAuthorizationFailed; errorCode=003100; statusCode=403", "Not authorized for this company", "3100")
  end

  def fault_response(request, fault)
    oauth = request.host == OAUTH
    case fault["kind"]
    when "refused" then oauth ? oauth_error(400, "invalid_grant") : forbidden
    when "rate_limited" then fault(429, "SERVICE", "message=ThrottleExceeded; errorCode=003001; statusCode=429", "Throttle exceeded", "3001", "Retry-After" => "60")
    when "unavailable" then fault(503, "SERVICE", "message=Service Unavailable; errorCode=003002", "QuickBooks Online is temporarily unavailable", "3002")
    else fault(400, "ValidationFault", "A business validation error has occurred", "#{fault['field'].presence || 'Amount'} is invalid", "6000")
    end
  end

  def fault(status, type, message, detail, code, headers = {})
    body = { Fault: { Error: [{ Message: message, Detail: detail, code: }], type: }, time: now }
    [status, { "Content-Type" => "application/json;charset=UTF-8", "intuit_tid" => SecureRandom.hex(16) }.merge(headers), [body.to_json]]
  end

  def oauth_error(status, code) = json(status, error: code)

  def json(status, body)
    [status, { "Content-Type" => "application/json;charset=UTF-8", "intuit_tid" => SecureRandom.hex(16) }, [body.to_json]]
  end
end
