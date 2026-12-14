# Salesforce's API, mocked in process for simulated connections (salesforce-connector D9). Only what
# SalesforceClient calls, with Salesforce's URLs, response shapes and error bodies
# ([{ "message", "errorCode" }]). Hosts: login.salesforce.com (OAuth) and the simulated org's
# instance. Records live in the simulator store. Worked examples H14, E23, E24, X13.
class SalesforceMockApi
  LOGIN = "login.salesforce.com".freeze
  INSTANCE = "simulated.my.salesforce.com".freeze
  HOSTS = [LOGIN, INSTANCE].freeze
  CLIENT_ID = "simulated-salesforce-client".freeze
  CLIENT_SECRET = "simulated-salesforce-secret".freeze
  API = %r{\A/services/data/v\d+\.\d+}
  PAGE = 200
  DAILY_LIMIT = 15_000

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

  SF_TYPES = { "string" => "string", "decimal" => "currency", "date" => "date", "boolean" => "boolean", "picklist" => "picklist",
               "integer" => "int", "datetime" => "datetime", "text" => "textarea" }.freeze

  private

  def route(request)
    path = request.path
    case [request.host, request.request_method]
    in [LOGIN, "POST"] if path == "/services/oauth2/token" then token(request)
    in [LOGIN, "POST"] if path == "/services/oauth2/revoke" then [200, {}, [""]]
    in [INSTANCE, _]
      return errors(401, "INVALID_SESSION_ID", "Session expired or invalid") unless live_token?(request) # X13

      api(request, path.sub(API, ""))
    else errors(404, "NOT_FOUND", "The requested resource does not exist")
    end
  end

  def api(request, path)
    case [request.request_method, path]
    in ["GET", "/query"] then query(request.params["q"].to_s, 0)
    in ["GET", %r{\A/query/(?<cursor>[A-Za-z0-9_-]+)\z}] then next_page(Regexp.last_match(:cursor))
    in ["GET", %r{\A/sobjects/(?<object>\w+)/describe\z}] then describe(Regexp.last_match(:object))
    in ["PATCH", %r{\A/composite/sobjects/(?<object>\w+)/(?<field>\w+)\z}]
      upsert(request, Regexp.last_match(:object), Regexp.last_match(:field))
    else errors(404, "NOT_FOUND", "The requested resource does not exist")
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    params = request.POST
    return oauth_error("invalid_client", "invalid client credentials") unless params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("salesforce", params["code"].to_s)
      return oauth_error("invalid_grant", "invalid authorization code") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      org = "00DSIM#{payload['entity_id'].to_s.rjust(9, '0')}"
      json(200, access_token: new_token(org), refresh_token: "5Aep#{SecureRandom.alphanumeric(40)}",
                instance_url: "https://#{INSTANCE}", id: "https://#{LOGIN}/id/#{org}/005SIM#{payload['user_id'].to_s.rjust(9, '0')}",
                token_type: "Bearer", issued_at: (Time.current.to_f * 1000).to_i.to_s, scope: "api refresh_token")
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error("invalid_grant", "expired access/refresh token") unless live.present? && secure_eq(params["refresh_token"], live)

      json(200, access_token: new_token(@connection.external_account_id), instance_url: "https://#{INSTANCE}", token_type: "Bearer",
                issued_at: (Time.current.to_f * 1000).to_i.to_s)
    else oauth_error("unsupported_grant_type", "grant type not supported")
    end
  end

  def new_token(org) = "#{org}!SIM#{SecureRandom.alphanumeric(60)}"

  # The connection's current token, unless a tester expired it (console: Expire session; E17)
  def live_token?(request)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && secure_eq(token, live) && !(expired.present? && secure_eq(token, expired))
  end

  def secure_eq(a, b) = ActiveSupport::SecurityUtils.secure_compare(a.to_s, b.to_s)

  # ── Query ───────────────────────────────────────────────────────────────────────────────────────

  def query(text, offset)
    parsed = SoqlSubset.parse(text)
    return errors(400, "INVALID_TYPE", "sObject type '#{parsed.from}' is not supported.") unless object?(parsed.from)

    rows = SoqlSubset.run(parsed, rows_for(parsed.from))
    page = rows.drop(offset).first(PAGE)
    done = offset + PAGE >= rows.size
    body = { totalSize: rows.size, done:, records: page.map { |row| shape(parsed, row) } }
    body[:nextRecordsUrl] = "/services/data/v62.0/query/#{cursor(text, offset + PAGE)}" unless done # E24
    json(200, body)
  rescue SoqlSubset::MalformedQuery => e
    errors(400, "MALFORMED_QUERY", e.message) # E23
  end

  def next_page(cursor)
    text, offset = JSON.parse(Base64.urlsafe_decode64(cursor)).values_at("q", "o")
    query(text.to_s, offset.to_i)
  rescue ArgumentError, JSON::ParserError
    errors(400, "INVALID_QUERY_LOCATOR", "invalid query locator")
  end

  def cursor(text, offset) = Base64.urlsafe_encode64({ q: text, o: offset }.to_json, padding: false)

  # Every stored field, plus Id, SystemModstamp and one level of relationship names
  def rows_for(object)
    records = store.of_type(object).to_a
    accounts = object == "Account" ? [] : store.of_type("Account").where(external_id: records.filter_map { |r| r.fields["AccountId"] }).to_a
    names = accounts.to_h { |a| [a.external_id, a.fields["Name"]] }
    records.map do |record|
      record.fields.merge("Id" => record.external_id, "SystemModstamp" => record.updated_at.utc,
                          "Account.Name" => names[record.fields["AccountId"]], "Owner.Name" => record.fields["OwnerName"])
    end
  end

  def shape(parsed, row)
    out = { "attributes" => { "type" => parsed.from, "url" => "/services/data/v62.0/sobjects/#{parsed.from}/#{row['Id']}" } }
    parsed.fields.each do |field|
      relation, name = field.split(".", 2)
      if name
        out[relation] = if row[field].nil?
                          nil
                        else
                          { "attributes" => { "type" => relation == "Owner" ? "User" : relation }, name => row[field] }
                        end
      else
        out[field] = typed(parsed.from, field, row[field])
      end
    end
    out
  end

  def typed(object, field, value)
    return value.utc.iso8601(3).sub("Z", "+0000") if value.is_a?(Time)

    case schema.fields(object).dig(field, "type")
    when "decimal" then value.present? ? BigDecimal(value.to_s).to_f : nil
    when "boolean" then value.to_s == "true"
    else value
    end
  rescue IntegrationSimulatorSchema::Invalid, ArgumentError
    value
  end

  # ── Describe and upsert ─────────────────────────────────────────────────────────────────────────

  def describe(object)
    return errors(404, "NOT_FOUND", "The requested resource does not exist") unless object?(object)

    fields = schema.fields(object).map { |name, rule| describe_field(name, rule) }
    id = { name: "Id", label: "Record ID", type: "id", length: 18, externalId: false, idLookup: true, createable: false, updateable: false,
           nillable: false, referenceTo: [] }
    json(200, name: object, label: schema.label(object), custom: object.end_with?("__c"), fields: [id] + fields)
  end

  # A field as Salesforce describes it (integration-field-mapping D10): its Salesforce type, length, whether it
  # is an external id, and what a lookup points to
  def describe_field(name, rule)
    type = rule["reference_to"] ? "reference" : SF_TYPES.fetch(rule["type"].to_s, "string")
    out = { name:, label: name.delete_suffix("__c").tr("_", " "),
            type:, length: rule["max_length"].to_i, externalId: rule["external_id"] == true, idLookup: rule["external_id"] == true,
            createable: true, updateable: true, nillable: rule["required"] != true, referenceTo: Array(rule["reference_to"]) }
    out[:picklistValues] = Array(rule["values"]).map { |v| { value: v, label: v, active: true } } if rule["type"] == "picklist"
    out
  end

  # Composite upsert by external id: [{ id, success, errors, created }] per record, allOrNone false.
  # The batch's existing records are loaded once; new ones are checked by the record rules and inserted
  # in one statement (a 200-record batch is a handful of queries, as in Salesforce).
  def upsert(request, object, field)
    return errors(404, "NOT_FOUND", "The requested resource does not exist") unless object?(object) # X10
    return errors(400, "INVALID_FIELD", "No such column '#{field}' on sobject of type #{object}") unless schema.fields(object).key?(field)

    body = parse_json(request)
    records = body.is_a?(Hash) ? Array(body["records"]) : []
    return errors(400, "JSON_PARSER_ERROR", "records must be a list of at most 200") if records.empty? || records.size > PAGE

    keys = records.map { |r| r[field].to_s }
    existing = store.of_type(object).where(json_value_in(field, keys)).index_by { |r| r.fields[field] }
    room = IntegrationSimulatorSchema::MAX_RECORDS - store.count
    inserts = []
    results = records.map do |record|
      result, insert = upsert_one(object, field, record, existing)
      if insert && (room -= 1).negative?
        result = failure("STORAGE_LIMIT_EXCEEDED", "storage limit exceeded", [])
        insert = nil
      end
      inserts << insert if insert
      result
    end
    IntegrationSimulatedRecord.insert_all!(inserts) if inserts.any?
    json(200, results)
  end

  def upsert_one(object, field, record, existing)
    attrs = record.except("attributes").transform_values { |v| v&.to_s }
    unknown = attrs.keys - schema.fields(object).keys
    return [failure("INVALID_FIELD", "No such column '#{unknown.first}' on sobject of type #{object}", unknown), nil] if unknown.any?

    if (found = existing[attrs[field]])
      found.update!(fields: schema.validate!(object, found.fields.merge(attrs)))
      [{ id: found.external_id, success: true, errors: [], created: false }, nil]
    else
      id = schema.new_external_id(object)
      now = Time.current
      row = { entity_id: @connection.entity_id, integration_connection_id: @connection.id, record_type: object, external_id: id,
              fields: schema.validate!(object, attrs), origin: "mock", created_at: now, updated_at: now }
      [{ id:, success: true, errors: [], created: true }, row]
    end
  rescue IntegrationSimulatorSchema::Invalid => e
    [failure("FIELD_INTEGRITY_EXCEPTION", e.message, []), nil]
  end

  # Records whose JSON field is one of the keys (the external id field of a batch)
  def json_value_in(field, keys)
    column = IntegrationSimulatedRecord.connection.adapter_name.match?(/mysql/i) ? "JSON_UNQUOTE(JSON_EXTRACT(fields, ?))" : "json_extract(fields, ?)"
    ["#{column} IN (?)", "$.#{field}", keys]
  end

  def failure(code, message, fields) = { success: false, errors: [{ statusCode: code, message:, fields: }] }

  # An object missing from this org (X10): the console lets a tester "uninstall" the CapHive object
  def object?(object)
    schema.record_types.include?(object) && Array(@connection&.settings_hash&.dig("simulated_missing_objects")).exclude?(object)
  end

  def store = @connection.integration_simulated_records.live
  def schema = IntegrationSimulatorSchema.for("salesforce")

  # Salesforce's answers for each fault (integration-simulated-systems D7)
  def fault_response(request, fault)
    login = request.host == LOGIN
    case fault["kind"]
    when "refused" then login ? oauth_error("invalid_grant", "expired access/refresh token") : errors(401, "INVALID_SESSION_ID", "Session expired or invalid")
    when "rate_limited" then errors(403, "REQUEST_LIMIT_EXCEEDED", "TotalRequests Limit exceeded.")
    when "unavailable" then errors(503, "SERVER_UNAVAILABLE", "Server unavailable")
    else
      field = fault["field"].presence || "Paid__c"
      errors(400, "INVALID_FIELD", "No such column '#{field}' on sobject of type CapHive_Commitment__c")
    end
  end

  def parse_json(request)
    JSON.parse(request.body.read.presence || "{}")
  rescue JSON::ParserError
    nil
  end

  def json(status, body)
    [status, { "Content-Type" => "application/json;charset=UTF-8", "Sforce-Limit-Info" => "api-usage=#{usage}/#{DAILY_LIMIT}" }, [body.to_json]]
  end

  def errors(status, code, message) = json(status, [{ message:, errorCode: code }])
  def oauth_error(code, description) = json(400, error: code, error_description: description)

  # Today's calls on this connection, or a tester's setting (E18)
  def usage
    override = @connection&.settings_hash&.dig("simulated_api_usage")
    return override.to_i if override

    @connection ? @connection.integration_simulated_api_calls.where(created_at: Time.current.beginning_of_day..).count + 1 : 1
  end
end
