# Thin client for the Zoho Books API calls the connector makes (accounting-connectors ③). Uses only the Faraday
# connection it is given and the data centre's API domain (checked by ZohoBooksProvider.api_domain!); every books call
# names the organisation. On 401 it renews the session once and repeats. Zoho's answers carry their own `code` (0 is
# success): 401/403 refused, 429/5xx temporary, anything else rejected with Zoho's message.
class ZohoBooksClient
  PER_PAGE = 200

  def initialize(http:, session:, api_domain:, organization_id:)
    raise ArgumentError, "not a Zoho API domain" unless ZohoBooksProvider::API_DOMAINS.include?(URI.parse(api_domain.to_s).host)

    @http = http
    @session = session
    @base = "#{api_domain}/books/v3"
    @organization_id = organization_id
  end

  # The organisations the sign-in can see (no organisation_id)
  def organizations = get("organizations", {}, organisation: false).fetch("organizations", [])

  # Every account of the chart of accounts, in pages of 200
  def accounts
    all = []
    (1..50).each do |page|
      body = get("chartofaccounts", { page:, per_page: PER_PAGE })
      all.concat(Array(body["chartofaccounts"]))
      break unless body.dig("page_context", "has_more_page") == true
    end
    all
  end

  # One period's profit and loss, accrual basis
  def profit_and_loss(from:, to:) = get("reports/profitandloss", { from_date: from.iso8601, to_date: to.iso8601, cash_based: false })

  # Balances on a date
  def balance_sheet(date:) = get("reports/balancesheet", { to_date: date.iso8601, cash_based: false })

  private

  def get(path, params = {}, organisation: true, renewed: false)
    token = @session.access_token
    query = organisation ? params.merge(organization_id: @organization_id) : params
    response = @http.get("#{@base}/#{path}", query, "Authorization" => "Zoho-oauthtoken #{token}", "Accept" => "application/json") do |req|
      req.options.open_timeout = 5
      req.options.timeout = 30
    end
    body = JSON.parse(response.body.to_s.presence || "{}")
    return body if response.status == 200 && body["code"].to_i.zero?

    if response.status == 401 && !renewed
      @session.renew!(token)
      return get(path, params, organisation:, renewed: true)
    end

    classify!(response, body)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Zoho sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def classify!(response, body)
    message = body.is_a?(Hash) ? body["message"].to_s : ""
    detail = "HTTP #{response.status} code #{body.is_a?(Hash) ? body['code'] : '?'}: #{message}".truncate(200)
    case response.status
    when 401, 403 then raise IntegrationProvider::Refused.new(detail, plain: "Zoho Books refused CapHive's access")
    when 429, 500..599 then raise IntegrationProvider::Transient.new(detail, retry_after: response.headers["Retry-After"]&.to_i)
    end
    raise IntegrationProvider::Rejected.new(detail, plain: message.present? ? "Zoho Books refused it: #{message}".truncate(255) : "Zoho Books rejected the request")
  end
end
