# Microsoft Entra ID and the Dataverse Web API v9.2, mocked in process for simulated Dynamics 365 connections
# (crm-connectors-hubspot-dynamics ⑥). Only what DynamicsClient and DynamicsProvider call, with Microsoft's URLs,
# response shapes ({ "error": { "code", "message" } }), annotations, paging and throttling. Hosts:
# login.microsoftonline.com (sign-in) and the simulated org. Records live in the simulator store.
# Worked examples DY E15, E16, X12; E10–E12, X8–X10.
class DynamicsMockApi
  LOGIN = "login.microsoftonline.com".freeze
  ORG = "simulated.crm.dynamics.com".freeze
  ORG_URL = "https://#{ORG}".freeze
  HOSTS = [LOGIN, ORG].freeze
  CLIENT_ID = "simulated-dynamics-client".freeze
  CLIENT_SECRET = "simulated-dynamics-secret".freeze
  API = "/api/data/v9.2".freeze
  MAX_PAGE = 5000
  TARGETS_MAX = 1000
  FORMATTED = "OData.Community.Display.V1.FormattedValue".freeze
  ATTRIBUTE_TYPES = { "string" => "String", "text" => "Memo", "integer" => "Integer", "boolean" => "Boolean", "date" => "DateTime",
                      "datetime" => "DateTime", "picklist" => "Picklist" }.freeze

  def hosts = HOSTS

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

  # The org id a firm's simulated sign-in gets (the same every time, so a reconnect is the same org)
  def self.organization_id(entity_id) = Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "caphive-simulated-dynamics-org-#{entity_id}")

  private

  def route(request)
    case request.host
    when LOGIN
      return token(request) if request.post? && request.path.match?(%r{\A/[\w.-]+/oauth2/v2\.0/token\z})

      oauth_error(404, "invalid_request", "AADSTS900561: The endpoint only accepts POST requests.")
    when ORG
      return [401, { "WWW-Authenticate" => %(Bearer authorization_uri=https://#{LOGIN}/common/oauth2/authorize, resource_id=#{ORG_URL}/) }, [""]] unless live_token?(request) # X12

      api(request, request.path.delete_prefix(API))
    else error(404, "0x80060888", "Resource not found.")
    end
  end

  def api(request, path)
    case [request.request_method, path]
    in ["GET", "/WhoAmI"] then who_am_i
    in ["GET", %r{\A/EntityDefinitions\(LogicalName='(?<name>\w+)'\)\z}] then entity_definition(Regexp.last_match(:name))
    in ["POST", %r{\A/(?<set>\w+)/Microsoft\.Dynamics\.CRM\.UpsertMultiple\z}] then upsert_multiple(request, Regexp.last_match(:set))
    in ["GET", %r{\A/(?<set>\w+)\z}] then query(request, Regexp.last_match(:set))
    else error(404, "0x80060888", "Resource not found for the segment '#{path.delete_prefix('/').split('/').first.to_s.truncate(60)}'.")
    end
  end

  # ── Entra ID ────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    params = request.POST
    return oauth_error(401, "invalid_client", "AADSTS7000215: Invalid client secret provided.") unless params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET
    return oauth_error(400, "invalid_scope", "AADSTS70011: The provided value for the input parameter 'scope' is not valid.") unless params["scope"].to_s.split.include?("#{ORG_URL}/.default")

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("dynamics", params["code"].to_s)
      return oauth_error(400, "invalid_grant", "AADSTS70008: The provided authorization code or refresh token has expired.") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      tokens
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error(400, "invalid_grant", "AADSTS70008: The provided authorization code or refresh token has expired.") unless live.present? && secure_eq(params["refresh_token"], live)

      tokens # Entra rotates the refresh token on every use (E10)
    else oauth_error(400, "unsupported_grant_type", "AADSTS70003: The app requested an unsupported grant type.")
    end
  end

  def tokens
    json(200, token_type: "Bearer", scope: "#{ORG_URL}/user_impersonation #{ORG_URL}/.default", expires_in: 3599, ext_expires_in: 3599,
              access_token: "eyJ0eXAiOiJKV1Qi.SIM.#{SecureRandom.alphanumeric(60)}", refresh_token: "0.AS.SIM.#{SecureRandom.alphanumeric(80)}")
  end

  def live_token?(request)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
    live = @connection&.credentials_hash&.dig("access_token")
    # The sign-in's own WhoAmI, before the connection exists: a token this mock issued
    return token.start_with?("eyJ0eXAiOiJKV1Qi.SIM.") && request.path == "#{API}/WhoAmI" if @connection.nil? && @entity_id

    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && secure_eq(token, live) && !(expired.present? && secure_eq(token, expired))
  end

  def secure_eq(a, b) = ActiveSupport::SecurityUtils.secure_compare(a.to_s, b.to_s)

  def who_am_i
    entity_id = @connection&.entity_id || @entity_id
    json(200, '@odata.context': "#{ORG_URL}#{API}/$metadata#Microsoft.Dynamics.CRM.WhoAmIResponse",
              BusinessUnitId: Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "bu-#{entity_id}"),
              UserId: Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "user-#{entity_id}"), OrganizationId: self.class.organization_id(entity_id))
  end

  # ── Metadata ────────────────────────────────────────────────────────────────────────────────────

  def entity_definition(name)
    return error(404, "0x80040217", "Could not find an entity with name #{name.truncate(60)}.") unless table?(name)

    attributes = schema.fields(name).map { |column, rule| attribute(column, rule) }
    attributes << { LogicalName: "#{name}id", AttributeType: "Uniqueidentifier", DisplayName: label(name.humanize), IsValidForCreate: false,
                    IsValidForUpdate: false }
    %w[createdon modifiedon].each do |column|
      attributes << { LogicalName: column, AttributeType: "DateTime", DisplayName: label(column.humanize), IsValidForCreate: false, IsValidForUpdate: false }
    end
    keys = schema.fields(name).select { |_, rule| rule["external_id"] }.keys.map { |column| { LogicalName: "#{column}_key", KeyAttributes: [column] } }
    json(200, '@odata.context': "#{ORG_URL}#{API}/$metadata#EntityDefinitions/$entity", LogicalName: name, EntitySetName: entity_set_of(name),
              PrimaryIdAttribute: "#{name}id", DisplayName: label(schema.label(name).singularize), Attributes: attributes, Keys: keys)
  end

  def attribute(column, rule)
    type = if rule["reference_to"] then "Lookup"
           elsif rule["type"] == "decimal" then rule["money"] ? "Money" : "Decimal"
           elsif column == "statecode" then "State"
           elsif column == "statuscode" then "Status"
           else ATTRIBUTE_TYPES.fetch(rule["type"].to_s, "String")
           end
    out = { LogicalName: column, AttributeType: type, DisplayName: label(column.delete_prefix("cap_").humanize), IsValidForCreate: true,
            IsValidForUpdate: true, MaxLength: rule["max_length"], Targets: rule["reference_to"] ? [rule["reference_to"]] : nil }
    out[:Format] = "DateOnly" if rule["type"] == "date"
    if rule["type"] == "picklist"
      labels = Array(rule["labels"])
      out[:OptionSet] = { Options: Array(rule["values"]).each_with_index.map { |v, i| { Value: v.to_i, Label: label(labels[i] || v) } } }
    end
    out.compact
  end

  def label(text) = { UserLocalizedLabel: { Label: text.to_s } }

  # ── Queries ─────────────────────────────────────────────────────────────────────────────────────

  def query(request, set)
    table = table_of(set)
    return error(404, "0x80060888", "Resource not found for the segment '#{set.truncate(60)}'.") unless table

    params = request.GET
    unsupported = params.keys.grep(/\A\$/) - %w[$select $filter $orderby $top $expand $skiptoken $count]
    return error(400, "0x80060888", "The query parameter #{unsupported.first} is not supported.") if unsupported.any? # E16

    select = params["$select"].to_s.split(",").map(&:strip).compact_blank
    unknown = select.reject { |c| readable?(table, c) }
    return error(400, "0x80060888", "Could not find a property named '#{unknown.first}' on type 'Microsoft.Dynamics.CRM.#{table}'.") if unknown.any?

    rows = store.of_type(table).to_a.map { |r| row(table, r) }
    rows = rows.select(&ODataSubset.parse(params["$filter"]))
    rows = order(rows, params["$orderby"])
    rows = rows.first(params["$top"].to_i) if params["$top"].to_i.positive?
    page_size = request.get_header("HTTP_PREFER").to_s[/odata\.maxpagesize=(\d+)/, 1].to_i
    page_size = MAX_PAGE unless page_size.between?(1, MAX_PAGE)
    offset = skiptoken_offset(params["$skiptoken"])
    page = rows.drop(offset).first(page_size)
    expand = expansions(table, params["$expand"].to_s)
    body = { '@odata.context': "#{ORG_URL}#{API}/$metadata##{set}(#{select.join(',')})",
             value: page.map { |r| shape(table, r, select, expand, request) } }
    if offset + page_size < rows.size # E12
      next_params = params.merge("$skiptoken" => Base64.urlsafe_encode64({ o: offset + page_size }.to_json, padding: false))
      body[:'@odata.nextLink'] = "#{ORG_URL}#{API}/#{set}?#{Rack::Utils.build_query(next_params)}"
    end
    json(200, body)
  rescue ODataSubset::MalformedQuery => e
    error(400, "0x80060888", e.message)
  end

  # Stored columns, with lookups read as _<column>_value, plus the row id and its times
  def row(table, record)
    out = { "#{table}id" => record.external_id, "createdon" => record.created_at.utc.iso8601, "modifiedon" => record.updated_at.utc.iso8601 }
    record.fields.each do |column, value|
      out[schema.fields(table).dig(column, "reference_to") ? "_#{column}_value" : column] = value
    end
    out
  end

  def readable?(table, column)
    columns = schema.fields(table)
    lookup = column[/\A_(\w+)_value\z/, 1]
    lookup ? columns.dig(lookup, "reference_to").present? : (columns.key?(column) || ["#{table}id", "createdon", "modifiedon"].include?(column))
  end

  def order(rows, spec)
    return rows if spec.blank?

    column, direction = spec.split(",").first.strip.split(/\s+/)
    sorted = rows.sort_by { |r| [r[column].nil? ? 1 : 0, r[column].to_s.downcase] }
    direction.to_s.casecmp?("desc") ? sorted.reverse : sorted
  end

  def skiptoken_offset(token)
    return 0 if token.blank?

    JSON.parse(Base64.urlsafe_decode64(token))["o"].to_i
  rescue ArgumentError, JSON::ParserError
    0
  end

  # parentaccountid($select=name),owninguser($select=fullname) → { "parentaccountid" => ["account", ["name"]] }
  def expansions(table, text)
    text.scan(/(\w+)\(\$select=([\w,]+)\)/).to_h do |nav, columns|
      target = schema.fields(table).dig(nav, "reference_to")
      raise ODataSubset::MalformedQuery, "Could not find a property named '#{nav}' on type 'Microsoft.Dynamics.CRM.#{table}'." unless target

      [nav, [target, columns.split(",")]]
    end
  end

  # Values as Dataverse returns them: numbers for money and option sets, the formatted value for lookups and
  # option sets when the client asks for annotations
  def shape(table, row, select, expand, request)
    annotate = request.get_header("HTTP_PREFER").to_s.include?("odata.include-annotations")
    out = { "@odata.etag" => %(W/"#{row['modifiedon'].to_s.delete('^0-9')}"), "#{table}id" => row["#{table}id"] }
    select.each do |column|
      out[column] = typed(table, column, row[column])
      lookup = column[/\A_(\w+)_value\z/, 1]
      next unless annotate && lookup && row[column]

      target = schema.fields(table).dig(lookup, "reference_to")
      out["#{column}@#{FORMATTED}"] = primary_name(target, row[column])
      out["#{column}@Microsoft.Dynamics.CRM.lookuplogicalname"] = target
    end
    expand.each do |nav, (target, columns)|
      related = row["_#{nav}_value"] && store.of_type(target).find_by(external_id: row["_#{nav}_value"])
      out[nav] = related && columns.index_with { |c| related.fields[c] }.merge("#{target}id" => related.external_id)
    end
    out
  end

  def typed(table, column, value)
    return value if value.nil?

    case schema.fields(table).dig(column, "type")
    when "decimal" then BigDecimal(value.to_s).to_f
    when "integer", "picklist" then value.to_i
    when "boolean" then value.to_s == "true"
    else value
    end
  rescue ArgumentError
    value
  end

  def primary_name(table, id)
    fields = store.of_type(table).find_by(external_id: id)&.fields || {}
    fields["name"] || fields["fullname"]
  end

  # ── UpsertMultiple ──────────────────────────────────────────────────────────────────────────────

  # All-or-nothing, like Dataverse's UpsertMultiple: a row is found by the table's alternate key; lookups arrive as
  # <column>@odata.bind: "/accounts(<id>)"
  def upsert_multiple(request, set)
    table = table_of(set)
    return error(404, "0x80060888", "Resource not found for the segment '#{set.truncate(60)}'.") unless table # X9

    targets = parse_json(request)&.dig("Targets")
    return error(400, "0x80040203", "Targets must be a list of 1 to #{TARGETS_MAX} rows.") unless targets.is_a?(Array) && targets.size.between?(1, TARGETS_MAX)

    key = schema.fields(table).find { |_, rule| rule["external_id"] }&.first
    rows = targets.map { |target| columns_of(table, target) }
    rows.each { |attrs| return error(400, "0x80048d0b", "A record with the specified key values does not exist: #{key} is required.") if attrs[key].blank? }
    existing = store.of_type(table).where(json_value_in(key, rows.pluck(key))).index_by { |r| r.fields[key] }
    ids = IntegrationSimulatedRecord.transaction do
      rows.map do |attrs|
        if (found = existing[attrs[key]])
          found.update!(fields: schema.validate!(table, found.fields.merge(attrs)))
          found.external_id
        else
          IntegrationSimulatedRecord.write!(@connection, table, attrs, origin: "mock").external_id
        end
      end
    end
    json(200, '@odata.context': "#{ORG_URL}#{API}/$metadata#Microsoft.Dynamics.CRM.UpsertMultipleResponse", Ids: ids)
  rescue UnknownProperty => e
    property_error(table, e.message) # X10
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "0x80040203", e.message)
  end

  class UnknownProperty < StandardError; end

  def columns_of(table, target)
    columns = schema.fields(table)
    target.except("@odata.type", "@odata.id").each_with_object({}) do |(name, value), out|
      if (column = name[/\A(\w+)@odata\.bind\z/, 1])
        raise UnknownProperty, column unless columns.dig(column, "reference_to")

        out[column] = value.to_s[/\(([0-9a-f-]{36})\)\z/i, 1]
      else
        raise UnknownProperty, name unless columns.key?(name) && !columns.dig(name, "reference_to")

        out[name] = value&.to_s
      end
    end
  end

  # ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

  # A table missing from this org (X9): the console lets a tester "uninstall" the CapHive table
  def table?(name)
    schema.record_types.include?(name) && Array(@connection&.settings_hash&.dig("simulated_missing_objects")).exclude?(name)
  end

  def table_of(set)
    table = schema.record_types.find { |t| entity_set_of(t) == set }
    table if table && table?(table)
  end

  def entity_set_of(table) = schema.record_type!(table)["entity_set"]

  def json_value_in(field, keys)
    column = IntegrationSimulatedRecord.connection.adapter_name.match?(/mysql/i) ? "JSON_UNQUOTE(JSON_EXTRACT(fields, ?))" : "json_extract(fields, ?)"
    ["#{column} IN (?)", "$.#{field}", keys]
  end

  def store = @connection.integration_simulated_records.live
  def schema = IntegrationSimulatorSchema.for("dynamics")

  def fault_response(request, fault)
    login = request.host == LOGIN
    case fault["kind"]
    when "refused"
      login ? oauth_error(400, "invalid_grant", "AADSTS70008: The provided authorization code or refresh token has expired.") : [401, {}, [""]]
    when "rate_limited" # E11
      json(429, { error: { code: "0x80072322", message: "Number of requests exceeded the limit of 6000 over time window of 300 seconds." } },
           "Retry-After" => "2")
    when "unavailable" then error(503, "0x80040216", "The service is temporarily unavailable.")
    else property_error("cap_commitment", fault["field"].presence || "cap_paid")
    end
  end

  def property_error(table, column)
    error(400, "0x80060891", "The property '#{column}' does not exist on type 'Microsoft.Dynamics.CRM.#{table}'. Make sure to only use property names that are defined by the type.")
  end

  def parse_json(request)
    JSON.parse(request.body.read.presence || "{}")
  rescue JSON::ParserError
    nil
  end

  def json(status, body, extra = {})
    [status, { "Content-Type" => "application/json; odata.metadata=minimal", "OData-Version" => "4.0",
               "x-ms-ratelimit-burst-remaining-xrm-requests" => "5999" }.merge(extra), [body.to_json]]
  end

  def error(status, code, message) = json(status, error: { code:, message: })

  def oauth_error(status, code, description)
    json(status, error: code, error_description: description, error_codes: [description[/\d+/].to_i],
                 timestamp: Time.current.utc.iso8601, trace_id: SecureRandom.uuid)
  end
end
