# Xero's API, mocked in process for simulated connections (xero-connector D11). Only what XeroClient
# and XeroProvider call, with Xero's URLs, report JSON and error bodies. Hosts: identity.xero.com
# (tokens) and api.xero.com (connections, accounting). Reports are computed from the simulator's
# MonthlyAmount records. Worked examples H11, E20, X12; E14 (rotating renewal), X8–X10.
class XeroMockApi
  IDENTITY = "identity.xero.com".freeze
  API = "api.xero.com".freeze
  HOSTS = [IDENTITY, API].freeze
  CLIENT_ID = "simulated-xero-client".freeze
  CLIENT_SECRET = "simulated-xero-secret".freeze
  DAY_LIMIT = 5000
  SECTIONS = [["Income", %w[REVENUE SALES]], ["Less Cost of Sales", %w[DIRECTCOSTS]], ["Plus Other Income", %w[OTHERINCOME]],
              ["Less Operating Expenses", %w[EXPENSE OVERHEADS DEPRECIATN]]].freeze

  def hosts = HOSTS

  # The connector whose simulated consent codes this mock redeems (xero_ledger reuses this mock)
  def consent_key = "xero"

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

  # Deterministic tenant ids for a simulated sign-in: the same firm always sees the same organisations
  def self.tenants(entity_id, count)
    names = ["Simulated Xero organisation", "Simulated Xero holdings"]
    Array.new(count.to_i.clamp(1, 2)) do |i|
      { "id" => Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "xero-conn-#{entity_id}-#{i}"),
        "tenantId" => Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "xero-tenant-#{entity_id}-#{i}"),
        "tenantType" => "ORGANISATION", "tenantName" => names[i], "createdDateUtc" => Time.current.utc.iso8601 }
    end
  end

  private

  def route(request)
    case [request.host, request.request_method, request.path]
    in [IDENTITY, "POST", "/connect/token"] then token(request)
    in [IDENTITY, "POST", "/connect/revocation"] then [200, {}, [""]]
    in [API, "GET", "/connections"] then connections(request)
    in [API, "GET", %r{\A/api\.xro/2\.0/(?<what>Accounts|Reports/ProfitAndLoss|Reports/BalanceSheet)\z}]
      accounting(request, Regexp.last_match(:what))
    else problem(404, "Not Found", "The resource you're looking for cannot be found")
    end
  end

  # ── Identity ────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    id, secret = Base64.decode64(request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Basic ")).split(":", 2)
    return oauth_error("invalid_client") unless id == CLIENT_ID && secret == CLIENT_SECRET

    params = request.POST
    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!(consent_key, params["code"].to_s)
      return oauth_error("invalid_grant") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      count = payload.dig("choice", "organisations").to_i.clamp(1, 2)
      issued(access: "xsim.#{payload['entity_id']}.#{count}.#{SecureRandom.alphanumeric(40)}")
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error("invalid_grant") unless live.present? && ActiveSupport::SecurityUtils.secure_compare(params["refresh_token"].to_s, live)
      # X9 — the company removed CapHive in Xero, so its renewal token no longer works
      return oauth_error("invalid_grant") if @connection.settings_hash["simulated_refresh_revoked"] == true

      issued(access: "xsim.#{@connection.entity_id}.1.#{SecureRandom.alphanumeric(40)}") # E14 — a new refresh token every time
    else oauth_error("unsupported_grant_type")
    end
  end

  def issued(access:)
    json(200, access_token: access, refresh_token: SecureRandom.alphanumeric(64), expires_in: 1800, token_type: "Bearer",
              scope: "openid profile email accounting.reports.read accounting.settings.read offline_access")
  end

  # ── Connections (organisations) ─────────────────────────────────────────────────────────────────

  def connections(request)
    token = bearer(request)
    if @connection
      return unauthorized unless live?(token)

      return json(200, [{ id: @connection.settings_hash["xero_connection_id"], tenantId: @connection.external_account_id, tenantType: "ORGANISATION",
                          tenantName: @connection.external_account_name, createdDateUtc: @connection.connected_at&.utc&.iso8601 }])
    end
    _, entity, count, = token.split(".")
    return unauthorized unless token.start_with?("xsim.") && entity.to_i == @entity_id.to_i

    json(200, self.class.tenants(entity, count))
  end

  # ── Accounting ──────────────────────────────────────────────────────────────────────────────────

  def accounting(request, what)
    return unauthorized unless live?(bearer(request))
    return problem(403, "Forbidden", "AuthorizationUnsuccessful") unless request.get_header("HTTP_XERO_TENANT_ID") == @connection.external_account_id

    case what
    when "Accounts" then json(200, Accounts: accounts.map { |a| account_json(a) })
    when "Reports/ProfitAndLoss" then profit_and_loss(request.params)
    else balance_sheet(request.params)
    end
  end

  def accounts = store.of_type("Account").order(:id).to_a

  def account_json(account)
    { AccountID: account.external_id, Code: account.fields["Code"], Name: account.fields["Name"], Type: account.fields["Type"],
      Class: account.fields["Class"], Status: "ACTIVE" }
  end

  # E20 — Xero's report layout: latest month first, then `periods` earlier months
  def months(to_date, periods)
    last = Date.iso8601(to_date.to_s).beginning_of_month
    Array.new(periods.to_i.clamp(0, 11) + 1) { |i| last << i }
  rescue Date::Error
    nil
  end

  def amounts
    @amounts ||= store.of_type("MonthlyAmount").to_a.to_h do |row|
      [[row.fields["AccountCode"], row.fields["Month"]], BigDecimal(row.fields["Amount"].to_s)]
    end
  end

  def profit_and_loss(params)
    cols = months(params["toDate"], params["periods"])
    return validation("toDate is not a valid date") unless cols

    sections = SECTIONS.filter_map do |title, types|
      accts = accounts.select { |a| types.include?(a.fields["Type"]) }
      section(title, accts, cols) if accts.any?
    end
    report("ProfitAndLoss", "Profit and Loss", cols.map { |m| m.strftime("%b %Y") }, sections)
  end

  def balance_sheet(params)
    cols = months(params["date"], params["periods"])
    return validation("date is not a valid date") unless cols

    bank = accounts.select { |a| a.fields["Type"] == "BANK" }
    report("BalanceSheet", "Balance Sheet", cols.map { |m| m.end_of_month.strftime("%-d %b %Y") }, [section("Bank", bank, cols)])
  end

  def section(title, accts, cols)
    rows = accts.map do |a|
      cells = cols.map { |m| cell(format("%.2f", amounts.fetch([a.fields["Code"], m.strftime("%Y-%m")], 0)), a.external_id) }
      { RowType: "Row", Cells: [cell(a.fields["Name"], a.external_id)] + cells }
    end
    totals = cols.map { |m| { Value: format("%.2f", accts.sum { |a| amounts.fetch([a.fields["Code"], m.strftime("%Y-%m")], 0) }) } }
    { RowType: "Section", Title: title, Rows: rows + [{ RowType: "SummaryRow", Cells: [{ Value: "Total #{title.sub(/\A(Less|Plus) /, '')}" }] + totals }] }
  end

  def cell(value, account_id) = { Value: value, Attributes: [{ Value: account_id, Id: "account" }] }

  def report(id, name, headers, sections)
    header = { RowType: "Header", Cells: [{ Value: "" }] + headers.map { |h| { Value: h } } }
    json(200, Reports: [{ ReportID: id, ReportName: name, ReportType: id, ReportTitles: [name, organisation_name],
                          ReportDate: Time.zone.today.strftime("%-d %B %Y"), UpdatedDateUTC: "/Date(#{(Time.current.to_f * 1000).to_i})/",
                          Rows: [header] + sections }])
  end

  def organisation_name = store.of_type("Organisation").first&.fields&.dig("Name").to_s

  # ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

  def store = @connection.integration_simulated_records.live
  def bearer(request) = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")

  # The connection's current token, unless a tester expired it (E14)
  def live?(token)
    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && ActiveSupport::SecurityUtils.secure_compare(token, live) && !(expired.present? && ActiveSupport::SecurityUtils.secure_compare(token, expired))
  end

  def unauthorized = problem(401, "Unauthorized", "TokenExpired: token expired at #{Time.current.utc.strftime('%m/%d/%Y %H:%M:%S')}")

  def fault_response(request, fault)
    identity = request.host == IDENTITY
    case fault["kind"]
    when "refused" then identity ? oauth_error("invalid_grant") : problem(403, "Forbidden", "AuthenticationUnsuccessful") # X8
    when "rate_limited" then [429, { "Retry-After" => "60", "X-Rate-Limit-Problem" => "minute", "Content-Type" => "application/json" }, [""]] # X10
    when "unavailable" then problem(503, "Service Unavailable", "The Xero API is temporarily unavailable")
    else validation("#{fault['field'].presence || 'Amount'} is not valid")
    end
  end

  def problem(status, title, detail) = json(status, Type: nil, Title: title, Status: status, Detail: detail, Instance: SecureRandom.uuid)
  def validation(message) = json(400, ErrorNumber: 10, Type: "ValidationException", Message: "A validation exception occurred", Elements: [{ ValidationErrors: [{ Message: message }] }])
  def oauth_error(code) = json(400, error: code)

  # Xero sends the remaining calls for the day on every answer; a tester can lower it (E16)
  def json(status, body)
    remaining = @connection&.settings_hash&.dig("simulated_day_remaining") || (DAY_LIMIT - (@connection ? @connection.integration_simulated_api_calls.where(created_at: Time.current.beginning_of_day..).count : 0))
    [status, { "Content-Type" => "application/json; charset=utf-8", "X-DayLimit-Remaining" => remaining.to_s, "X-MinLimit-Remaining" => "59" }, [body.to_json]]
  end
end
