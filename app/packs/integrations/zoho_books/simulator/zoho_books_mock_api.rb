# Zoho Books' API, mocked in process for simulated connections (accounting-connectors ③, the
# integration-simulated-systems pattern). Only what ZohoBooksClient and ZohoBooksProvider call, with Zoho's URLs, JSON
# (`code` 0 is success) and error bodies — including Zoho's habit of answering token errors with HTTP 200 and an
# `error` key. Hosts: the India, US and EU accounts servers and API domains. Reports are computed from the simulator's
# MonthlyAmount records; a bank or cash account's amount is its month-end balance.
class ZohoBooksMockApi
  ACCOUNTS = %w[accounts.zoho.in accounts.zoho.com accounts.zoho.eu].freeze
  APIS = %w[www.zohoapis.in www.zohoapis.com www.zohoapis.eu].freeze
  HOSTS = (ACCOUNTS + APIS).freeze
  CLIENT_ID = "1000.SIMULATEDZOHOCLIENT".freeze
  CLIENT_SECRET = "simulated-zoho-secret".freeze
  ORG_NAMES = ["Simulated Zoho organisation", "Simulated Zoho holdings"].freeze
  # Profit and loss groups in Zoho's layout: [top group, group, account types]
  PL_GROUPS = [["Gross Profit", "Operating Income", %w[income]], ["Gross Profit", "Cost of Goods Sold", %w[cost_of_goods_sold]],
               ["Operating Profit", "Operating Expense", %w[expense]], ["Net Profit/Loss", "Non Operating Income", %w[other_income]],
               ["Net Profit/Loss", "Non Operating Expense", %w[other_expense]]].freeze

  def hosts = HOSTS

  def consent_key = "zoho_books"

  # Deterministic organisation ids: the same firm always sees the same organisations
  def self.organizations(entity_id, count)
    Array.new(count.to_i.clamp(1, 2)) do |i|
      { organization_id: (60_000_000_000 + (entity_id.to_i * 10) + i).to_s, name: ORG_NAMES[i], contact_name: "Simulated founder",
        email: "accounts@example.com", is_default_org: i.zero?, plan_type: 1, version: "india", currency_code: "INR", currency_symbol: "₹",
        country: "India", fiscal_year_start_month: 3, time_zone: "Asia/Calcutta", is_org_active: true }
    end
  end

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
    accounts = ACCOUNTS.include?(request.host)
    case [accounts, request.request_method, request.path]
    in [true, "POST", "/oauth/v2/token"] then token(request)
    in [true, "POST", "/oauth/v2/token/revoke"] then json(200, status: "success")
    in [false, "GET", "/books/v3/organizations"] then organizations(request)
    in [false, "GET", "/books/v3/chartofaccounts" | "/books/v3/reports/profitandloss" | "/books/v3/reports/balancesheet"] then books(request)
    else json(404, code: 5, message: "Invalid URL Passed")
    end
  end

  # ── Accounts server ─────────────────────────────────────────────────────────────────────────────

  def token(request)
    params = request.params
    return json(200, error: "invalid_client") unless params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!(consent_key, params["code"].to_s)
      return json(200, error: "invalid_code") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      count = payload.dig("choice", "organisations").to_i.clamp(1, 2)
      json(200, access_token: "1000.zsim.#{payload['entity_id']}.#{count}.#{SecureRandom.hex(16)}", refresh_token: "1000.#{SecureRandom.hex(32)}",
                scope: ZohoBooksProvider::SCOPES, api_domain: "https://#{api_domain_for(request.host)}", token_type: "Bearer", expires_in: 3600)
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return json(200, error: "invalid_code") unless live.present? && ActiveSupport::SecurityUtils.secure_compare(params["refresh_token"].to_s, live)
      return json(200, error: "invalid_code") if @connection.settings_hash["simulated_refresh_revoked"] == true

      # Zoho keeps the refresh token: only a new access token comes back
      json(200, access_token: "1000.zsim.#{@connection.entity_id}.1.#{SecureRandom.hex(16)}", scope: ZohoBooksProvider::SCOPES,
                api_domain: "https://#{api_domain_for(request.host)}", token_type: "Bearer", expires_in: 3600)
    else json(200, error: "unsupported_grant_type")
    end
  end

  def api_domain_for(accounts_host) = accounts_host.sub("accounts.zoho", "www.zohoapis")

  # ── Books API ───────────────────────────────────────────────────────────────────────────────────

  def organizations(request)
    token = bearer(request)
    if @connection
      return unauthorized unless live?(token)

      org = self.class.organizations(@connection.entity_id, 2).find { |o| o[:organization_id] == @connection.external_account_id.to_s }
      return json(200, code: 0, message: "success", organizations: [org || { organization_id: @connection.external_account_id, name: organisation_name }])
    end
    _, _, entity, count, = token.split(".")
    return unauthorized unless token.start_with?("1000.zsim.") && entity.to_i == @entity_id.to_i

    json(200, code: 0, message: "success", organizations: self.class.organizations(entity, count))
  end

  def books(request)
    return unauthorized unless live?(bearer(request))
    return not_associated(request.params["organization_id"]) unless request.params["organization_id"].to_s == @connection.external_account_id.to_s

    case request.path
    when "/books/v3/chartofaccounts" then chart_of_accounts(request.params)
    when "/books/v3/reports/profitandloss" then profit_and_loss(request.params)
    else balance_sheet(request.params)
    end
  end

  def chart_of_accounts(params)
    per_page = params["per_page"].to_i.clamp(1, 200)
    per_page = 200 if params["per_page"].blank?
    page = params["page"].to_i.clamp(1, 10_000)
    all = accounts
    rows = all.drop((page - 1) * per_page).first(per_page)
    json(200, code: 0, message: "success", chartofaccounts: rows.map { |a| account_json(a) },
              page_context: { page:, per_page:, has_more_page: all.size > page * per_page, report_name: "Chart of Accounts", applied_filter: "AccountType.All" })
  end

  def accounts = store.of_type("Account").order(:id).to_a

  def account_json(account)
    f = account.fields
    { account_id: account.external_id, account_name: f["account_name"], account_code: f["account_code"].to_s, account_type: f["account_type"],
      is_user_created: true, is_system_account: false, is_active: true, can_show_in_ze: false, parent_account_id: "", parent_account_name: "",
      depth: 0, has_attachment: false, is_child_present: false, child_count: "", documents: [], created_time: account.created_at.iso8601,
      last_modified_time: account.updated_at.iso8601 }
  end

  def amounts
    @amounts ||= store.of_type("MonthlyAmount").to_a.to_h do |row|
      [[row.fields["account_code"], row.fields["Month"]], BigDecimal(row.fields["Amount"].to_s)]
    end
  end

  def months_between(from, to)
    list = []
    month = from.beginning_of_month
    while month <= to && list.size < 24
      list << month
      month = month.next_month
    end
    list
  end

  def profit_and_loss(params)
    from = Date.iso8601(params["from_date"].to_s)
    to = Date.iso8601(params["to_date"].to_s)
    months = months_between(from, to).map { |m| m.strftime("%Y-%m") }
    tops = PL_GROUPS.group_by(&:first).map do |top, groups|
      children = groups.filter_map do |_, name, types|
        accts = accounts.select { |a| types.include?(a.fields["account_type"]) }
        group(name, accts, months) if accts.any?
      end
      { name: top, total: children.sum { |c| c[:total] }, account_transactions: children }
    end
    json(200, code: 0, message: "success", profit_and_loss: tops,
              page_context: { report_name: "Profit and Loss", from_date: from.iso8601, to_date: to.iso8601, cash_based: params["cash_based"] == "true" })
  rescue Date::Error
    json(400, code: 4, message: "Invalid value passed for from_date")
  end

  def balance_sheet(params)
    date = Date.iso8601(params["to_date"].to_s)
    month = [date.beginning_of_month.strftime("%Y-%m")]
    cash = group("Cash", accounts.select { |a| a.fields["account_type"] == "cash" }, month)
    bank = group("Bank", accounts.select { |a| a.fields["account_type"] == "bank" }, month)
    current = { name: "Current Assets", total: cash[:total] + bank[:total], account_transactions: [cash, bank] }
    json(200, code: 0, message: "success",
              balance_sheet: [{ name: "Assets", total: current[:total], account_transactions: [current] },
                              { name: "Liabilities & Equities", total: 0, account_transactions: [] }],
              page_context: { report_name: "Balance Sheet", to_date: date.iso8601, cash_based: false })
  rescue Date::Error
    json(400, code: 4, message: "Invalid value passed for to_date")
  end

  def group(name, accts, months)
    rows = accts.map do |a|
      total = months.sum { |m| amounts.fetch([a.fields["account_code"], m], 0) }
      { account_id: a.external_id, account_code: a.fields["account_code"].to_s, name: a.fields["account_name"], total: total.to_f.round(2) }
    end
    { name:, total: rows.sum { |r| r[:total] }.round(2), account_transactions: rows }
  end

  def organisation_name = store.of_type("Organization").first&.fields&.dig("name").to_s

  # ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

  def store = @connection.integration_simulated_records.live
  def bearer(request) = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Zoho-oauthtoken ")

  def live?(token)
    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && ActiveSupport::SecurityUtils.secure_compare(token, live) && !(expired.present? && ActiveSupport::SecurityUtils.secure_compare(token, expired))
  end

  def unauthorized = json(401, code: 57, message: "You are not authorized to perform this operation")

  def not_associated(org_id)
    json(401, code: 6041, message: "This user is not associated with the CompanyID/CompanyName:#{org_id.to_s.truncate(30)}.")
  end

  def fault_response(request, fault)
    accounts = ACCOUNTS.include?(request.host)
    case fault["kind"]
    when "refused" then accounts ? json(200, error: "invalid_code") : unauthorized
    when "rate_limited" then json(429, { code: 44, message: "You have made too many requests continuously. Please try again after some time." }, "Retry-After" => "60")
    when "unavailable" then json(503, code: 1, message: "Zoho Books is temporarily unavailable")
    else json(400, code: 4, message: "Invalid value passed for #{fault['field'].presence || 'account_id'}")
    end
  end

  def json(status, body, headers = {})
    remaining = (@connection&.settings_hash&.dig("simulated_day_remaining") || 1000).to_s
    [status, { "Content-Type" => "application/json;charset=UTF-8", "X-Rate-Limit-Remaining" => remaining }.merge(headers), [body.to_json]]
  end
end
