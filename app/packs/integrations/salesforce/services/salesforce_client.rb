# Thin client for the Salesforce REST calls the connector makes (salesforce-connector card ④). Uses
# only the Faraday connection it is given (real network, or the simulated org). On 401 it renews the
# session once and repeats the request; Salesforce's answers are classified (design ④ table).
# Records the org's API usage from Sforce-Limit-Info. Worked examples E17, E19, E23, X9–X11, X13.
class SalesforceClient
  VERSION = "v62.0".freeze
  MAX_PAGES = 10
  BATCH = 200

  attr_reader :usage

  def initialize(http:, session:)
    @http = http
    @session = session
  end

  # All records (following nextRecordsUrl, at most 10 pages)
  def query(soql)
    body = request(:get, "/services/data/#{VERSION}/query", params: { q: soql })
    records = body["records"]
    pages = 1
    while body["nextRecordsUrl"].present? && pages < MAX_PAGES
      body = request(:get, body["nextRecordsUrl"])
      records += body["records"]
      pages += 1
    end
    records
  end

  # nil when the object isn't in the org
  def describe(object)
    request(:get, "/services/data/#{VERSION}/sobjects/#{object}/describe")
  rescue IntegrationProvider::Rejected => e
    raise unless e.message.start_with?("NOT_FOUND")

    nil
  end

  # Upserts ≤ 200 records of `object` by the external id `field`; per-record results
  def upsert(object, field, records)
    raise ArgumentError, "at most #{BATCH} records" if records.size > BATCH

    request(:patch, "/services/data/#{VERSION}/composite/sobjects/#{object}/#{field}",
            body: { allOrNone: false, records: records.map { |r| { attributes: { type: object } }.merge(r) } })
  end

  private

  def request(method, path, params: nil, body: nil, renewed: false)
    token = @session.access_token
    response = @http.run_request(method, url(path), body&.to_json, headers(token)) do |req|
      req.params.update(params) if params
      req.options.open_timeout = 5
      req.options.timeout = 20
    end
    record_usage(response)
    return parse(response) if response.status.between?(200, 299)
    return retry_renewed(method, path, params, body, token) if response.status == 401 && !renewed # E17

    classify!(response)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def retry_renewed(method, path, params, body, token)
    @session.renew!(token)
    request(method, path, params:, body:, renewed: true)
  end

  def url(path)
    path.start_with?("http") ? path : "#{@session.instance_url}#{path}"
  end

  def headers(token)
    { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json", "Accept" => "application/json" }
  end

  def parse(response)
    response.body.to_s.strip.empty? ? {} : JSON.parse(response.body)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Salesforce sent an unreadable answer"
  end

  # Salesforce answers [{ "message", "errorCode" }] on errors
  def classify!(response)
    error = Array(parse_errors(response)).first || {}
    code = error["errorCode"].to_s
    message = "#{code}: #{error['message']}".truncate(200)
    case response.status
    when 401 then raise IntegrationProvider::Refused.new(message, plain: "Salesforce refused CapHive's access") # X9, X13
    when 403
      raise IntegrationProvider::Transient, message if code == "REQUEST_LIMIT_EXCEEDED" # E19

      raise IntegrationProvider::Refused.new(message, plain: "Salesforce refused CapHive's access")
    when 429, 500..599 then raise IntegrationProvider::Transient, message
    end
    raise IntegrationProvider::Rejected.new(message, plain: plain_for(code, error["message"].to_s))
  end

  def plain_for(code, text)
    case code
    when "INVALID_FIELD" then "Salesforce rejected field #{text[/'([^']+)'/, 1] || 'unknown'}" # X11
    when "NOT_FOUND" then "Install the CapHive commitment object in Salesforce first" # X10
    when "MALFORMED_QUERY" then "Salesforce rejected the query"
    else "Salesforce rejected the request (#{code.presence || 'error'})"
    end
  end

  def parse_errors(response)
    JSON.parse(response.body.to_s)
  rescue JSON::ParserError
    []
  end

  # "api-usage=1840/15000"
  def record_usage(response)
    used, max = response.headers["Sforce-Limit-Info"].to_s[%r{api-usage=(\d+/\d+)}, 1]&.split("/")&.map(&:to_i)
    @usage = { "used" => used, "max" => max } if used && max&.positive?
  end
end
