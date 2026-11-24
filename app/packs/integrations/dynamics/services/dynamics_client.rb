# Thin client for the Dataverse Web API v9.2 calls the connector makes (crm-connectors-hubspot-dynamics ⑤). Uses only
# the Faraday connection it is given (real network, or the simulated org) and the org URL of the connection's
# session. On 401 it renews the session once and repeats the request; Dataverse's answers are classified (design ⑤
# table). Table and column names reach a URL only after DynamicsProvider#api_name! (S5); OData strings are quoted
# here. Worked examples DY E10–E12, X8–X10.
class DynamicsClient
  API = "/api/data/v9.2".freeze
  PAGE = 100
  MAX_PAGES = 10
  BATCH = 100
  ANNOTATIONS = 'odata.include-annotations="OData.Community.Display.V1.FormattedValue,Microsoft.Dynamics.CRM.lookuplogicalname"'.freeze

  def initialize(http:, session:)
    @http = http
    @session = session
    @entities = {}
  end

  # OData string literal: single quotes doubled
  def self.quote(value) = "'#{value.to_s.gsub("'", "''")}'"

  # A table's definition (columns, alternate keys, entity set), or nil when the org has no such table
  def entity(logical)
    return @entities[logical] if @entities.key?(logical)

    select = "LogicalName,EntitySetName,PrimaryIdAttribute,DisplayName"
    expand = "Attributes($select=LogicalName,AttributeType,DisplayName,IsValidForCreate,IsValidForUpdate),Keys($select=LogicalName,KeyAttributes)"
    @entities[logical] = begin
      request(:get, "#{API}/EntityDefinitions(LogicalName='#{logical}')", params: { "$select" => select, "$expand" => expand })
    rescue IntegrationProvider::Rejected => e
      raise unless e.message.start_with?("404")

      nil
    end
  end

  def entity_set(logical)
    entity(logical)&.dig("EntitySetName").presence ||
      raise(IntegrationProvider::Rejected.new("404 no table #{logical}", plain: "Install the CapHive commitment table in Dynamics 365 first"))
  end

  # Every page (at most MAX_PAGES, following @odata.nextLink); @return the rows
  def query(set, select:, filter: nil, orderby: nil, expand: nil, top: nil)
    params = { "$select" => select.join(","), "$filter" => filter, "$orderby" => orderby, "$expand" => expand.presence, "$top" => top }.compact
    page = request(:get, "#{API}/#{set}", params:, prefer: "odata.maxpagesize=#{PAGE},#{ANNOTATIONS}")
    rows = Array(page["value"])
    pages = 1
    while page["@odata.nextLink"].present? && pages < MAX_PAGES
      page = request(:get, page["@odata.nextLink"], prefer: "odata.maxpagesize=#{PAGE},#{ANNOTATIONS}")
      rows.concat(Array(page["value"]))
      pages += 1
    end
    rows
  end

  # ≤ 100 rows of `logical` by its alternate key; all-or-nothing (Dataverse's UpsertMultiple rule)
  def upsert_multiple(logical, targets)
    raise ArgumentError, "at most #{BATCH} rows" if targets.size > BATCH

    body = { Targets: targets.map { |t| { "@odata.type" => "Microsoft.Dynamics.CRM.#{logical}" }.merge(t) } }
    Array(request(:post, "#{API}/#{entity_set(logical)}/Microsoft.Dynamics.CRM.UpsertMultiple", body:)["Ids"])
  end

  def who_am_i = request(:get, "#{API}/WhoAmI")

  private

  def request(method, path, params: nil, body: nil, prefer: nil, renewed: false)
    token = @session.access_token
    url = path.start_with?("http") ? path : "#{@session.instance_url}#{path}"
    response = @http.run_request(method, url, body&.to_json, headers(token, prefer)) do |req|
      req.params.update(params) if params
      req.options.open_timeout = 5
      req.options.timeout = 30
    end
    return parse(response) if response.status.between?(200, 299)
    return retry_renewed(method, path, params, body, prefer, token) if response.status == 401 && !renewed # E10

    classify!(response)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def retry_renewed(method, path, params, body, prefer, token)
    @session.renew!(token)
    request(method, path, params:, body:, prefer:, renewed: true)
  end

  def headers(token, prefer)
    out = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json", "Accept" => "application/json",
            "OData-MaxVersion" => "4.0", "OData-Version" => "4.0" }
    out["Prefer"] = prefer if prefer
    out
  end

  def parse(response)
    response.body.to_s.strip.empty? ? {} : JSON.parse(response.body)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Dynamics 365 sent an unreadable answer"
  end

  # Dataverse answers { "error": { "code", "message" } }
  def classify!(response)
    error = parse_error(response)
    text = error["message"].to_s
    message = "#{response.status} #{error['code']}: #{text}".truncate(300)
    case response.status
    when 401, 403 then raise IntegrationProvider::Refused.new(message, plain: "Dynamics 365 refused CapHive's access") # X8
    when 429 then raise IntegrationProvider::Transient.new(message, retry_after: response.headers["Retry-After"].to_i) # E11
    when 500..599 then raise IntegrationProvider::Transient, message
    end
    raise IntegrationProvider::Rejected.new(message, plain: plain_for(response.status, text, error["code"]))
  end

  def plain_for(status, text, code)
    if status == 404 || text.start_with?("Resource not found for the segment")
      "Install the CapHive commitment table in Dynamics 365 first" # X9
    elsif (column = text[/The property '(\w+)' does not exist/, 1] || text[/Could not find a property named '(\w+)'/, 1])
      "Dynamics 365 rejected column #{column}" # X10
    else
      "Dynamics 365 rejected the request (#{code.presence || 'error'})"
    end
  end

  def parse_error(response)
    parsed = JSON.parse(response.body.to_s)
    parsed.is_a?(Hash) && parsed["error"].is_a?(Hash) ? parsed["error"] : {}
  rescue JSON::ParserError
    {}
  end
end
