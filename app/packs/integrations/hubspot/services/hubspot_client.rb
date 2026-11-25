# Thin client for the HubSpot CRM calls the connector makes (crm-connectors-hubspot-dynamics ④). Uses only the
# Faraday connection it is given (real network, or the simulated portal). On 401 it renews the session once and
# repeats the request; HubSpot's answers are classified (design ④ table). Object and property names reach a URL or
# a filter only after HubspotProvider#api_name! (S5); values travel as JSON.
# Worked examples HS E4, E5, E7, X2–X4, X6.
class HubspotClient
  BASE = "https://api.hubapi.com".freeze
  BATCH = 100
  SEARCH_PAGE = 100
  MAX_PAGES = 10
  DEFAULT_RETRY = 10 # seconds: HubSpot's rolling window when it names none

  def initialize(http:, session:)
    @http = http
    @session = session
  end

  # The object's properties, or nil when the portal has no such object
  def properties(object)
    request(:get, "/crm/v3/properties/#{object}")["results"]
  rescue IntegrationProvider::Rejected => e
    raise unless e.plain.to_s.start_with?("Create the CapHive")

    nil
  end

  # Every page of a search (at most MAX_PAGES); @return [results, requests made]
  def search(object, body)
    results = []
    after = nil
    pages = 0
    loop do
      page = request(:post, "/crm/v3/objects/#{object}/search", body: body.merge(limit: SEARCH_PAGE, after:).compact)
      results.concat(Array(page["results"]))
      pages += 1
      after = page.dig("paging", "next", "after")
      break if after.blank? || pages >= MAX_PAGES
    end
    results
  end

  # ≤ 100 records of `object` by their unique property; all-or-nothing (HubSpot's batch rule)
  def batch_upsert(object, id_property, inputs)
    raise ArgumentError, "at most #{BATCH} records" if inputs.size > BATCH

    body = { inputs: inputs.map { |i| { idProperty: id_property, id: i[:id], properties: i[:properties] } } }
    Array(request(:post, "/crm/v3/objects/#{object}/batch/upsert", body:)["results"])
  end

  def batch_read(object, ids, properties)
    ids.each_slice(BATCH).flat_map do |batch|
      Array(request(:post, "/crm/v3/objects/#{object}/batch/read", body: { properties:, inputs: batch.map { |id| { id: id.to_s } } })["results"])
    end
  end

  # Records of `object` by a unique property's values rather than their ids (crm-two-way-read-back). HubSpot answers
  # 207 with an error entry for values it doesn't hold; only the records found are returned.
  def batch_read_by(object, id_property, values, properties)
    values.each_slice(BATCH).flat_map do |batch|
      body = { idProperty: id_property, properties:, inputs: batch.map { |value| { id: value.to_s } } }
      Array(request(:post, "/crm/v3/objects/#{object}/batch/read", body:)["results"])
    end
  end

  # Default (primary) associations from `object` records to companies: [[from id, company id]]
  def associate_companies(object, pairs)
    pairs.each_slice(BATCH) do |batch|
      request(:put, "/crm/v4/associations/#{object}/companies/batch/associate/default",
              body: { inputs: batch.map { |from, to| { from: { id: from.to_s }, to: { id: to.to_s } } } })
    end
  end

  # { record id => first associated company id }
  def companies_of(object, ids)
    ids.each_slice(BATCH).with_object({}) do |batch, out|
      body = { inputs: batch.map { |id| { id: id.to_s } } }
      Array(request(:post, "/crm/v4/associations/#{object}/companies/batch/read", body:)["results"]).each do |r|
        company = Array(r["to"]).first&.dig("toObjectId")
        out[r.dig("from", "id").to_s] = company.to_s if company
      end
    end
  end

  # { owner id => { "name", "email" } }
  def owners
    Array(request(:get, "/crm/v3/owners", params: { limit: 100 })["results"]).to_h do |o|
      [o["id"].to_s, { "name" => [o["firstName"], o["lastName"]].compact_blank.join(" "), "email" => o["email"] }]
    end
  end

  private

  def request(method, path, params: nil, body: nil, renewed: false)
    token = @session.access_token
    response = @http.run_request(method, "#{BASE}#{path}", body&.to_json, headers(token)) do |req|
      req.params.update(params) if params
      req.options.open_timeout = 5
      req.options.timeout = 20
    end
    return parse(response) if response.status.between?(200, 299)
    return retry_renewed(method, path, params, body, token) if response.status == 401 && !renewed # E4

    classify!(response)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def retry_renewed(method, path, params, body, token)
    @session.renew!(token)
    request(method, path, params:, body:, renewed: true)
  end

  def headers(token)
    { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json", "Accept" => "application/json" }
  end

  def parse(response)
    response.body.to_s.strip.empty? ? {} : JSON.parse(response.body)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "HubSpot sent an unreadable answer"
  end

  # HubSpot answers { status: "error", message, category } on errors
  def classify!(response)
    error = parse_error(response)
    category = error["category"].to_s
    message = "#{category}: #{error['message']}".truncate(300)
    case response.status
    when 401, 403 then raise IntegrationProvider::Refused.new(message, plain: "HubSpot refused CapHive's access") # X2, X6
    when 429 then raise IntegrationProvider::Transient.new(message, retry_after: retry_after(response)) # E5
    when 500..599 then raise IntegrationProvider::Transient, message
    end
    raise IntegrationProvider::Rejected.new(message, plain: plain_for(response.status, error["message"].to_s, category))
  end

  def plain_for(status, text, category)
    if status == 404 || text.start_with?("Unable to infer object type")
      "Create the CapHive commitment object in HubSpot first" # X3
    elsif (name = text[/Property \\?"([^"\\]+)\\?" does not exist/, 1])
      "HubSpot rejected property #{name}" # X4
    else
      "HubSpot rejected the request (#{category.presence || 'error'})"
    end
  end

  # Retry-After when HubSpot sends it, else its rolling window
  def retry_after(response)
    seconds = response.headers["Retry-After"].to_i
    return seconds if seconds.positive?

    window = response.headers["X-HubSpot-RateLimit-Interval-Milliseconds"].to_i / 1000
    window.positive? ? window : DEFAULT_RETRY
  end

  def parse_error(response)
    parsed = JSON.parse(response.body.to_s)
    parsed.is_a?(Hash) ? parsed : {}
  rescue JSON::ParserError
    {}
  end
end
