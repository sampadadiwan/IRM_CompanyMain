# Thin client for the QuickBooks Online Accounting API calls the connector makes (accounting-connectors ②). Uses only
# the Faraday connection it is given and one of Intuit's two API hosts; every path names the company (realmId) and
# carries the minor version Intuit requires. On 401 it renews the session once and repeats; Intuit's Fault answers
# are classified like Xero's: 401/403 refused, 429/5xx temporary, anything else rejected with Intuit's message.
class QuickbooksClient
  MINOR_VERSION = "75".freeze
  PAGE = 1000 # Intuit's MAXRESULTS ceiling

  def initialize(http:, session:, realm_id:, host:)
    raise ArgumentError, "not an Intuit API host" unless QuickbooksProvider::API_HOSTS.value?(host)
    raise ArgumentError, "bad realm id" unless realm_id.to_s.match?(QuickbooksProvider::REALM)

    @http = http
    @session = session
    @realm = realm_id.to_s
    @host = host
  end

  # The company's name and country (sign-in checks the token can see this realm)
  def company_info = get("companyinfo/#{@realm}").fetch("CompanyInfo", {})

  # Every account, active or not (an inactive account still has history), in pages of 1,000
  def accounts
    all = []
    start = 1
    loop do
      page = Array(query("SELECT * FROM Account WHERE Active IN (true, false) STARTPOSITION #{start} MAXRESULTS #{PAGE}").dig("QueryResponse", "Account"))
      all.concat(page)
      break if page.size < PAGE

      start += PAGE
    end
    all
  end

  # One column per month from `from` to `to` (then a Total column), accrual basis
  def profit_and_loss(from:, to:) = report("ProfitAndLoss", from:, to:)

  # Month-end balances, one column per month
  def balance_sheet(from:, to:) = report("BalanceSheet", from:, to:)

  private

  def query(text) = get("query", { query: text })

  def report(name, from:, to:)
    get("reports/#{name}", { start_date: from.iso8601, end_date: to.iso8601, summarize_column_by: "Month", accounting_method: "Accrual" })
  end

  def get(path, params = {}, renewed: false)
    token = @session.access_token
    response = @http.get("https://#{@host}/v3/company/#{@realm}/#{path}", params.merge(minorversion: MINOR_VERSION),
                         "Authorization" => "Bearer #{token}", "Accept" => "application/json") do |req|
      req.options.open_timeout = 5
      req.options.timeout = 30
    end
    body = JSON.parse(response.body.to_s.presence || "{}")
    return body if response.status == 200 && !body.key?("Fault")
    return renew_and_retry(path, params, token) if response.status == 401 && !renewed

    classify!(response, body)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "QuickBooks sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def renew_and_retry(path, params, token)
    @session.renew!(token)
    get(path, params, renewed: true)
  end

  def classify!(response, body)
    error = Array(body.is_a?(Hash) ? body.dig("Fault", "Error") : nil).first || {}
    detail = [error["Message"], error["Detail"]].compact_blank.join(": ")
    case response.status
    when 401, 403 then raise IntegrationProvider::Refused.new("HTTP #{response.status}: #{detail}".truncate(200), plain: "QuickBooks refused CapHive's access")
    when 429, 500..599
      raise IntegrationProvider::Transient.new("HTTP #{response.status}", retry_after: response.headers["Retry-After"]&.to_i)
    end
    message = error["Detail"].presence || error["Message"].presence
    raise IntegrationProvider::Rejected.new("HTTP #{response.status}: #{detail}".truncate(200),
                                            plain: message ? "QuickBooks refused it: #{message}".truncate(255) : "QuickBooks rejected the request")
  end
end
