# HubSpot's API, mocked in process for simulated connections (crm-connectors-hubspot-dynamics ⑥). Only what
# HubspotClient and HubspotProvider call, with HubSpot's URLs, response shapes, error bodies
# ({ status: "error", message, category }) and rate-limit headers. One host: api.hubapi.com (OAuth and CRM).
# Records live in the simulator store. Worked examples HS E14, X12, X15; E5, E7, X3, X4, X6.
class HubspotMockApi
  HOST = "api.hubapi.com".freeze
  HOSTS = [HOST].freeze
  CLIENT_ID = "simulated-hubspot-client".freeze
  CLIENT_SECRET = "simulated-hubspot-secret".freeze
  PORTAL_BASE = 40_000_000
  SEARCH_MAX = 200
  BATCH_MAX = 100
  INTERVAL_MS = 10_000
  INTERVAL_MAX = 110
  READ_ONLY = %w[hs_object_id createdate hs_lastmodifieddate].freeze
  HS_TYPES = { "string" => %w[string text], "text" => %w[string textarea], "decimal" => %w[number number], "integer" => %w[number number],
               "date" => %w[date date], "datetime" => %w[datetime date], "boolean" => %w[enumeration booleancheckbox],
               "picklist" => %w[enumeration select] }.freeze

  def hosts = HOSTS

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(request, fault)
    end

    route(request)
  end

  # The portal id a firm's simulated sign-in gets (the same every time, so a reconnect is the same portal)
  def self.portal_id(entity_id) = (PORTAL_BASE + entity_id.to_i).to_s

  private

  def route(request)
    path = request.path
    case [request.request_method, path]
    in ["POST", "/oauth/v1/token"] then token(request)
    in ["GET", %r{\A/oauth/v1/access-tokens/(?<token>[^/]+)\z}] then token_info(Regexp.last_match(:token))
    in ["DELETE", %r{\A/oauth/v1/refresh-tokens/[^/]+\z}] then [204, headers, [""]]
    else
      return error(401, "INVALID_AUTHENTICATION", "Authentication credentials not found.") unless live_token?(request) # X12
      return missing_scopes if Array(@connection&.settings_hash&.dig("simulated_missing_scopes")).any? # X6

      api(request, path)
    end
  end

  def api(request, path)
    case [request.request_method, path]
    in ["GET", %r{\A/crm/v3/properties/(?<object>\w+)\z}] then properties(Regexp.last_match(:object))
    in ["POST", %r{\A/crm/v3/objects/(?<object>\w+)/search\z}] then search(request, Regexp.last_match(:object))
    in ["POST", %r{\A/crm/v3/objects/(?<object>\w+)/batch/upsert\z}] then upsert(request, Regexp.last_match(:object))
    in ["POST", %r{\A/crm/v3/objects/(?<object>\w+)/batch/read\z}] then batch_read(request, Regexp.last_match(:object))
    in ["PUT", %r{\A/crm/v4/associations/(?<from>\w+)/(?<to>\w+)/batch/associate/default\z}]
      associate(request, Regexp.last_match(:from), Regexp.last_match(:to))
    in ["POST", %r{\A/crm/v4/associations/(?<from>\w+)/(?<to>\w+)/batch/read\z}]
      read_associations(request, Regexp.last_match(:from), Regexp.last_match(:to))
    in ["GET", "/crm/v3/owners"] then owners
    else error(404, "OBJECT_NOT_FOUND", "Resource not found")
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    params = request.POST
    return oauth_error("BAD_CLIENT_ID", "missing or unknown client id") unless params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("hubspot", params["code"].to_s)
      return oauth_error("BAD_AUTH_CODE", "missing or unknown auth code") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      json(200, token_type: "bearer", access_token: new_token(self.class.portal_id(payload["entity_id"])),
                refresh_token: "na1-#{SecureRandom.uuid}", expires_in: 1800)
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error("BAD_REFRESH_TOKEN", "missing or invalid refresh token") unless live.present? && secure_eq(params["refresh_token"], live)

      json(200, token_type: "bearer", access_token: new_token(@connection.external_account_id), refresh_token: live, expires_in: 1800)
    else oauth_error("BAD_GRANT_TYPE", "grant type not supported")
    end
  end

  # Tokens carry their portal id, as HubSpot's do, so the token lookup can name the portal
  def new_token(portal) = "CN#{portal}-SIM-#{SecureRandom.alphanumeric(48)}"

  def token_info(token)
    portal = token[/\ACN(\d+)-SIM-/, 1]
    return json(404, status: "error", message: "access token not found", category: "OBJECT_NOT_FOUND") unless portal

    json(200, token:, user: "admin@simulated-portal.example.com", hub_domain: "simulated-portal.hubspot.com", hub_id: portal.to_i,
              app_id: 1_000_001, expires_in: 1800, user_id: 7_000_001, token_type: "access", scopes: HubspotProvider::SCOPES.split)
  end

  def live_token?(request)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && secure_eq(token, live) && !(expired.present? && secure_eq(token, expired))
  end

  def secure_eq(a, b) = ActiveSupport::SecurityUtils.secure_compare(a.to_s, b.to_s)

  # ── Properties (describe) ──────────────────────────────────────────────────────────────────────

  def properties(object)
    return object_not_found(object) unless object?(object)

    own = schema.fields(object).reject { |_, rule| rule["association"] }.map { |name, rule| property(name, rule) }
    standard = READ_ONLY.map do |name|
      { name:, label: name.humanize, type: name == "hs_object_id" ? "number" : "datetime", fieldType: name == "hs_object_id" ? "number" : "date",
        hasUniqueValue: false, options: [], modificationMetadata: { readOnlyValue: true, archivable: false } }
    end
    json(200, results: own + standard)
  end

  def property(name, rule)
    type, field_type = HS_TYPES.fetch(rule["type"].to_s, %w[string text])
    options = if rule["type"] == "boolean"
                [{ label: "Yes", value: "true", hidden: false }, { label: "No", value: "false", hidden: false }]
              else
                Array(rule["values"]).each_with_index.map { |v, i| { label: v.to_s.humanize, value: v, displayOrder: i, hidden: false } }
              end
    { name:, label: name.humanize, type:, fieldType: field_type, hasUniqueValue: rule["external_id"] == true, options:,
      description: rule["help"].to_s, modificationMetadata: { readOnlyValue: false, archivable: true } }
  end

  # ── Search ──────────────────────────────────────────────────────────────────────────────────────

  def search(request, object)
    return object_not_found(object) unless object?(object)

    body = parse_json(request)
    return validation_error("Invalid input JSON") unless body.is_a?(Hash)

    limit = body["limit"].to_i.clamp(1, SEARCH_MAX)
    offset = body["after"].to_i
    rows = store.of_type(object).to_a.map { |r| row(r) }
    rows = rows.select { |r| matches_groups?(r, Array(body["filterGroups"]), object) }
    rows = rows.select { |r| r.values.any? { |v| v.to_s.downcase.include?(body["query"].to_s.downcase) } } if body["query"].present?
    rows = sort(rows, Array(body["sorts"]).first)
    page = rows.drop(offset).first(limit)
    out = { total: rows.size, results: page.map { |r| result(object, r, Array(body["properties"])) } }
    out[:paging] = { next: { after: (offset + limit).to_s, link: "?after=#{offset + limit}" } } if offset + limit < rows.size # E7
    json(200, out)
  end

  # Every stored property plus HubSpot's own id and times, as HubSpot returns them (strings)
  def row(record)
    record.fields.merge("hs_object_id" => record.external_id, "createdate" => record.created_at.utc.iso8601(3),
                        "hs_lastmodifieddate" => record.updated_at.utc.iso8601(3), "_id" => record.external_id)
  end

  def result(object, row, wanted)
    names = (wanted.presence || %w[name dealname email]) + %w[hs_object_id createdate hs_lastmodifieddate]
    props = names.uniq.index_with { |n| row[n] }
    props.except!(*schema.fields(object).select { |_, rule| rule["association"] }.keys)
    { id: row["_id"], properties: props, createdAt: row["createdate"], updatedAt: row["hs_lastmodifieddate"], archived: false }
  end

  # filterGroups are ORed; the filters in a group are ANDed (HubSpot's rule)
  def matches_groups?(row, groups, object)
    return true if groups.empty?

    groups.any? { |group| Array(group["filters"]).all? { |f| matches?(row, f, object) } }
  end

  def matches?(row, filter, object)
    name = filter["propertyName"].to_s
    value = row[name]
    case filter["operator"]
    when "EQ" then compare(object, name, value, filter["value"]).zero?
    when "NEQ" then !compare(object, name, value, filter["value"]).zero?
    when "GT" then compare(object, name, value, filter["value"]).positive?
    when "GTE" then compare(object, name, value, filter["value"]) >= 0
    when "LT" then compare(object, name, value, filter["value"]).negative?
    when "LTE" then compare(object, name, value, filter["value"]) <= 0
    when "IN" then Array(filter["values"]).any? { |v| compare(object, name, value, v).zero? }
    when "CONTAINS_TOKEN" then value.to_s.downcase.include?(filter["value"].to_s.delete("*").downcase)
    when "HAS_PROPERTY" then value.present?
    else false
    end
  end

  # Times compare as times (HubSpot takes epoch milliseconds or ISO), numbers as numbers, text ignoring case
  def compare(object, name, left, right)
    return 1 if left.nil?

    if %w[hs_lastmodifieddate createdate].include?(name)
      time(left) <=> time(right)
    elsif %w[decimal integer].include?(schema.fields(object).dig(name, "type"))
      BigDecimal(left.to_s) <=> BigDecimal(right.to_s)
    else
      left.to_s.downcase <=> right.to_s.downcase
    end
  rescue ArgumentError
    -1
  end

  def time(value) = value.to_s.match?(/\A\d+\z/) ? Time.zone.at(value.to_i / 1000.0) : Time.zone.parse(value.to_s)

  def sort(rows, spec)
    return rows.sort_by { |r| r["_id"].to_i } unless spec

    name = spec["propertyName"].to_s
    sorted = rows.sort_by { |r| [r[name].nil? ? 1 : 0, name.include?("date") && r[name] ? time(r[name]) : r[name].to_s.downcase, r["_id"].to_i] }
    spec["direction"] == "DESCENDING" ? sorted.reverse : sorted
  end

  # ── Batch upsert, read, associations, owners ────────────────────────────────────────────────────

  # All-or-nothing, like HubSpot's batch endpoints: an unknown property fails the whole batch (X4)
  def upsert(request, object)
    return object_not_found(object) unless object?(object) # X3

    inputs = parse_json(request)&.dig("inputs")
    return validation_error("Invalid input JSON") unless inputs.is_a?(Array) && inputs.any?
    return validation_error("Batch input must have at most #{BATCH_MAX} inputs") if inputs.size > BATCH_MAX

    id_property = inputs.first["idProperty"].to_s
    return validation_error("#{id_property} is not a unique property") unless schema.fields(object).dig(id_property, "external_id")

    properties = schema.fields(object).reject { |_, rule| rule["association"] }.keys
    unknown = inputs.flat_map { |i| i["properties"].to_h.keys }.uniq - properties
    return property_error(unknown.first) if unknown.any?

    existing = store.of_type(object).where(json_value_in(id_property, inputs.map { |i| i["id"].to_s })).index_by { |r| r.fields[id_property] }
    results = inputs.map { |input| upsert_one(object, id_property, input, existing) }
    json(200, status: "COMPLETE", results:, startedAt: Time.current.utc.iso8601(3), completedAt: Time.current.utc.iso8601(3))
  rescue IntegrationSimulatorSchema::Invalid => e
    validation_error(e.message)
  end

  def upsert_one(object, id_property, input, existing)
    attrs = input["properties"].to_h.transform_values { |v| v&.to_s }.merge(id_property => input["id"].to_s)
    if (found = existing[input["id"].to_s])
      found.update!(fields: schema.validate!(object, found.fields.merge(attrs)))
      record = found
      created = false
    else
      record = IntegrationSimulatedRecord.write!(@connection, object, attrs, origin: "mock")
      created = true
    end
    { id: record.external_id, properties: record.fields.merge("hs_object_id" => record.external_id), new: created,
      createdAt: record.created_at.utc.iso8601(3), updatedAt: record.updated_at.utc.iso8601(3), archived: false }
  end

  def batch_read(request, object)
    return object_not_found(object) unless object?(object)

    body = parse_json(request) || {}
    ids = Array(body["inputs"]).filter_map { |i| i["id"].to_s.presence }
    return validation_error("Batch input must have at most #{BATCH_MAX} inputs") if ids.size > BATCH_MAX

    # crm-two-way-read-back — idProperty reads by a unique property's values instead of record ids
    id_property = body["idProperty"].to_s.presence
    return validation_error("#{id_property} is not a unique property") if id_property && !schema.fields(object).dig(id_property, "external_id")

    records = id_property ? store.of_type(object).where(json_value_in(id_property, ids)).to_a : store.of_type(object).where(external_id: ids).to_a
    wanted = Array(body["properties"])
    wanted |= [id_property] if id_property
    results = records.map { |r| result(object, row(r), wanted) }
    found = id_property ? records.map { |r| r.fields[id_property].to_s } : records.map(&:external_id)
    missing = ids - found
    return json(200, status: "COMPLETE", results:) if missing.empty?

    # HubSpot's partial answer: 207 with the ids it couldn't find (a deleted record is archived, not returned)
    json(207, status: "COMPLETE", results:, numErrors: 1,
              errors: [{ status: "error", category: "OBJECT_NOT_FOUND", message: "Could not get some #{object.upcase} objects, they may be deleted or not exist. Check that ids are valid.",
                         context: { ids: missing }, subCategory: "crm.objects.OBJECT_NOT_FOUND" }])
  end

  # Default associations: the "from" record keeps its primary company in associatedcompanyid
  def associate(request, from, to)
    return object_not_found(from) unless object?(from) && to == "companies"

    inputs = Array(parse_json(request)&.dig("inputs"))
    records = store.of_type(from).where(external_id: inputs.map { |i| i.dig("from", "id").to_s }).index_by(&:external_id)
    results = inputs.filter_map do |input|
      record = records[input.dig("from", "id").to_s] || next
      record.update!(fields: record.fields.merge("associatedcompanyid" => input.dig("to", "id").to_s))
      { fromObjectTypeId: from, fromObjectId: record.external_id.to_i, toObjectTypeId: to, toObjectId: input.dig("to", "id").to_i,
        labels: [] }
    end
    json(200, status: "COMPLETE", results:)
  end

  def read_associations(request, from, to)
    return object_not_found(from) unless object?(from) && to == "companies"

    ids = Array(parse_json(request)&.dig("inputs")).map { |i| i["id"].to_s }.first(1000)
    results = store.of_type(from).where(external_id: ids).filter_map do |record|
      company = record.fields["associatedcompanyid"].presence || next
      { from: { id: record.external_id },
        to: [{ toObjectId: company.to_i, associationTypes: [{ category: "HUBSPOT_DEFINED", typeId: 5, label: "Primary" }] }] }
    end
    json(200, status: "COMPLETE", results:)
  end

  def owners
    results = store.of_type("owners").order(:id).limit(100).map do |o|
      { id: o.external_id, email: o.fields["email"], firstName: o.fields["firstName"], lastName: o.fields["lastName"], archived: false }
    end
    json(200, results:)
  end

  # ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

  # An object missing from this portal (X3): the console lets a tester "delete" the CapHive object
  def object?(object)
    object != "owners" && schema.record_types.include?(object) &&
      Array(@connection&.settings_hash&.dig("simulated_missing_objects")).exclude?(object)
  end

  def json_value_in(field, keys)
    column = IntegrationSimulatedRecord.connection.adapter_name.match?(/mysql/i) ? "JSON_UNQUOTE(JSON_EXTRACT(fields, ?))" : "json_extract(fields, ?)"
    ["#{column} IN (?)", "$.#{field}", keys]
  end

  def store = @connection.integration_simulated_records.live
  def schema = IntegrationSimulatorSchema.for("hubspot")

  def fault_response(request, fault)
    case fault["kind"]
    when "refused"
      return oauth_error("BAD_REFRESH_TOKEN", "missing or invalid refresh token") if request.path == "/oauth/v1/token"

      error(401, "EXPIRED_AUTHENTICATION", "The OAuth token used to make this call expired.")
    when "rate_limited" # E5
      json(429, { status: "error", message: "You have reached your ten_secondly_rolling limit.", errorType: "RATE_LIMIT",
                  policyName: "TEN_SECONDLY_ROLLING", category: "RATE_LIMITS", correlationId: SecureRandom.uuid },
           "X-HubSpot-RateLimit-Remaining" => "0", "Retry-After" => "1")
    when "unavailable" then error(502, "BAD_GATEWAY", "Bad Gateway")
    else property_error(fault["field"].presence || "paid")
    end
  end

  def missing_scopes
    json(403, status: "error", category: "MISSING_SCOPES", correlationId: SecureRandom.uuid,
              message: "This app hasn't been granted all required scopes to make this call.",
              errors: [{ message: "One or more of the following scopes are required.", context: { requiredGranularScopes: ["crm.objects.deals.read"] } }])
  end

  def property_error(name)
    detail = [{ isValid: false, message: "Property \"#{name}\" does not exist", error: "PROPERTY_DOESNT_EXIST", name: }].to_json
    error(400, "VALIDATION_ERROR", "Property values were not valid: #{detail}")
  end

  def object_not_found(object) = error(400, "VALIDATION_ERROR", "Unable to infer object type from: #{object.to_s.truncate(60)}")
  def validation_error(message) = error(400, "VALIDATION_ERROR", message)

  def parse_json(request)
    JSON.parse(request.body.read.presence || "{}")
  rescue JSON::ParserError
    nil
  end

  def headers(extra = {})
    { "Content-Type" => "application/json;charset=utf-8", "X-HubSpot-RateLimit-Interval-Milliseconds" => INTERVAL_MS.to_s,
      "X-HubSpot-RateLimit-Max" => INTERVAL_MAX.to_s, "X-HubSpot-RateLimit-Remaining" => (INTERVAL_MAX - 1).to_s }.merge(extra)
  end

  def json(status, body, extra = {}) = [status, headers(extra), [body.to_json]]
  def error(status, category, message) = json(status, status: "error", message:, correlationId: SecureRandom.uuid, category:)
  def oauth_error(status, message) = json(400, status:, message:, correlationId: SecureRandom.uuid)
end
