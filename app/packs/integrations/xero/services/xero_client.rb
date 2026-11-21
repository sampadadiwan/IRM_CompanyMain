# Thin client for the Xero calls the connector makes (xero-connector card ④). Uses only the Faraday
# connection it is given; every accounting call names the organisation (xero-tenant-id). On 401 it
# renews the session once and repeats; Xero's answers are classified per design ④. Records
# X-DayLimit-Remaining for the daily-limit guard. Worked examples E14, E16, X8–X10.
class XeroClient
  API = "https://api.xero.com".freeze
  DAY_LIMIT = 5000

  attr_reader :day_remaining

  def initialize(http:, session:, tenant_id:)
    @http = http
    @session = session
    @tenant_id = tenant_id
  end

  def accounts = get("/api.xro/2.0/Accounts").fetch("Accounts", [])

  # Xero returns `periods` earlier months beside `month` (latest first)
  def profit_and_loss(month, periods:)
    get("/api.xro/2.0/Reports/ProfitAndLoss", { fromDate: month.beginning_of_month.iso8601, toDate: month.end_of_month.iso8601, periods:, timeframe: "MONTH" }).fetch("Reports", []).first
  end

  def balance_sheet(date, periods:)
    get("/api.xro/2.0/Reports/BalanceSheet", { date: date.iso8601, periods:, timeframe: "MONTH" }).fetch("Reports", []).first
  end

  private

  def get(path, params = {}, renewed: false)
    token = @session.access_token
    response = @http.get("#{API}#{path}", params, "Authorization" => "Bearer #{token}", "xero-tenant-id" => @tenant_id.to_s,
                                                  "Accept" => "application/json") do |req|
      req.options.open_timeout = 5
      req.options.timeout = 20
    end
    @day_remaining = response.headers["X-DayLimit-Remaining"]&.to_i
    return JSON.parse(response.body.to_s.presence || "{}") if response.status == 200
    return renew_and_retry(path, params, token) if response.status == 401 && !renewed # E14

    classify!(response)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Xero sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def renew_and_retry(path, params, token)
    @session.renew!(token)
    get(path, params, renewed: true)
  end

  def classify!(response)
    body = JSON.parse(response.body.to_s.presence || "{}") rescue {} # rubocop:disable Style/RescueModifier
    detail = body.is_a?(Hash) ? (body["Detail"] || body["Message"]).to_s : ""
    case response.status
    when 401, 403 then raise IntegrationProvider::Refused.new("HTTP #{response.status}: #{detail}".truncate(200), plain: "Xero refused CapHive's access") # X8
    when 429, 500..599
      raise IntegrationProvider::Transient.new("HTTP #{response.status}", retry_after: response.headers["Retry-After"]&.to_i) # X10
    end
    raise IntegrationProvider::Rejected.new("HTTP #{response.status}: #{detail}".truncate(200), plain: "Xero rejected the request")
  end
end
