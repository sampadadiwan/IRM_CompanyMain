# The HubSpot connector (crm-connectors-hubspot-dynamics ④): sign-in (HubSpot's OAuth app install, renewed
# sessions), CapHive commitment figures upserted to a custom object for matched investors on CapHive's events and
# on Send all figures (each new record associated with the LP's company, A1, A2), won deals fetched into the review
# list, and companies matched by the connection's match keys. Real and simulated connections run this same code;
# only the HTTP connection differs. Worked examples HS H2–H7, E2–E8, X2–X6.
class HubspotProvider < IntegrationProvider
  AUTHORIZE_HOST = "app.hubspot.com".freeze
  TOKEN_URL = "https://api.hubapi.com/oauth/v1/token".freeze
  SCOPES = "oauth crm.objects.companies.read crm.objects.contacts.read crm.objects.deals.read crm.objects.owners.read " \
           "crm.objects.custom.read crm.objects.custom.write crm.schemas.companies.read crm.schemas.deals.read crm.schemas.custom.read".freeze
  PUSH_EVENTS = %w[capital_call.approved capital_remittance.paid capital_distribution.approved].freeze
  NAME = IntegrationFieldMapping::NAME

  DEFAULTS = IntegrationFieldCatalogue::Defaults.new(
    outbound_object: "p_caphive_commitment", external_id_field: "caphive_id",
    outbound: { "fund" => "fund", "folio" => "folio", "currency" => "currency", "committed" => "committed", "called" => "called",
                "paid" => "paid", "unfunded" => "unfunded", "distributed" => "distributed", "caphive_url" => "caphive_url" },
    inbound_object: "deals",
    inbound: { "name" => "dealname", "account" => "company.hs_object_id", "account_name" => "company.name", "amount" => "amount",
               "close_date" => "closedate", "stage" => "dealstage", "owner" => "owner.name" },
    won_field: "dealstage", won_value: "closedwon"
  )

  def key = "hubspot"
  def label = "HubSpot"
  def description = "LP figures on a CapHive commitment object; won deals to review"
  def capabilities = %i[push_events pull]
  def supported_events = PUSH_EVENTS
  def default_subscriptions = PUSH_EVENTS
  def send_all? = true
  def read_back? = true
  def matching? = true
  def owner_types = ["Entity"]

  # integration-instant-sync — a HubSpot workflow's "Send a webhook" action calls CapHive when a deal is won
  def push_sync? = true

  def push_setup_steps
    [["Create a workflow", "Automation › Workflows › Deal-based, enrolled when Deal stage is Closed won."],
     ["Add Send a webhook", "Method POST, the push address below; Authentication: API key in a request header named X-CapHive-Token with the token."],
     ["Turn it on", "Review and turn on the workflow. CapHive syncs within a minute of each call."]]
  end

  def pass_interval = 60.minutes
  def authorize_host = AUTHORIZE_HOST

  def crm_defaults = DEFAULTS
  def account_object = "companies"
  def account_word = "Company"
  def deal_word = "deal"
  def match_field_example = "pan"
  def inbound_currency_hint = "e.g. deal_currency_code (multi-currency portals)"
  def account_link_note = "HubSpot links each record to the LP's company by association"
  def same_account_on_reconnect? = true

  def configured? = client_id.present? && client_secret.present?

  def simulated_default_choice = { "portal" => "Simulated portal" }
  def simulated_connection_name = "HubSpot · Simulated portal (simulated)"

  def simulated_consent_text
    { request: "CapHive is requesting access to the Simulated portal HubSpot account.",
      detail: "CapHive will keep CapHive commitment records on matched companies and read won deals.", prompt: "Account" }
  end

  # A company for each of the firm's investors (up to 500), so matching works in a demo straight away
  def simulated_dynamic_seed(connection)
    connection.entity.investors.order(:investor_name).limit(500).pluck(:investor_name).map do |name|
      { "record_type" => "companies", "fields" => { "name" => name } }
    end
  end

  # The console's Mark Closed won (H14): what fundraising does in HubSpot
  def simulated_deal_type = "deals"
  def simulated_win_label = "Mark Closed won"
  def simulated_won?(fields) = fields["dealstage"] == "closedwon"
  def simulated_deal_name(fields) = "#{fields['dealname']} (#{fields['dealstage']})"
  def simulated_win(fields) = fields.merge("dealstage" => "closedwon", "closedate" => Time.zone.today.iso8601)

  def authorize_url(state:)
    "https://#{AUTHORIZE_HOST}/oauth/authorize?#{URI.encode_www_form(client_id:, redirect_uri:, scope: SCOPES, state:)}"
  end

  # H2 — the grant names the portal by its hub id, read from HubSpot's token lookup
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:)
    info = token_info(http, json.fetch("access_token"))
    portal = info["hub_id"].to_s
    raise IntegrationProvider::Rejected, "HubSpot returned no portal" unless portal.match?(/\A\d{1,20}\z/)

    name = simulated ? "Simulated portal" : "Portal #{portal}"
    settings = { "hub_domain" => info["hub_domain"].to_s.first(255), "granted_scopes" => Array(info["scopes"]), "cursors" => {} }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: portal, external_account_name: name, name: "HubSpot · #{name}#{' (simulated)' if simulated}", settings:)
  end

  # Used by IntegrationOauthSession to renew (E4, X2)
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, **params)
  end

  def revoke(connection)
    token = connection.credentials_hash["refresh_token"].to_s
    http_for(connection).delete("https://api.hubapi.com/oauth/v1/refresh-tokens/#{CGI.escape(token)}") if token.present?
    true
  end

  # ── Figures out ─────────────────────────────────────────────────────────────────────────────────

  # H3–H5, E2, E3, X3, X4 — changed commitments upserted by the unique property; new ones associated with the company
  def deliver_event(connection, payload)
    api = client(connection)
    IntegrationCrmFigures.deliver(connection, payload, batch_size: HubspotClient::BATCH) { |batch, mapping| send_batch(api, batch, mapping) }
  end

  # ── Read back (crm-two-way-read-back): companies still there; records edited or deleted in HubSpot put right ──

  # RB E4 — companies by id (≤ 100 a request); a deleted (archived) or merged-away company isn't answered by its id.
  # HubSpot ids are numbers: anything else can't be asked about, so it is kept (never unmatched on a technicality).
  def existing_account_ids(_connection, api, ids)
    numeric, other = ids.partition { |id| id.to_s.match?(/\A\d{1,20}\z/) }
    other + api.batch_read("companies", numeric, ["name"]).map { |c| c["id"].to_s }
  end

  # RB H1, H2 — the custom object's records by its unique property (idProperty), only the mapped properties;
  # HubSpot answers every value as a string
  def read_back_records(_connection, api, mapping, external_ids)
    properties = ([mapping.external_id_field] + mapping.rows.map(&:external_field)).uniq
    ([mapping.object] + properties).each { |name| api_name!(name) }
    api.batch_read_by(mapping.object, mapping.external_id_field, external_ids, properties)
       .to_h { |r| [r.dig("properties", mapping.external_id_field).to_s, r["properties"].to_h] }
  end

  # RB H1, H2 — the same upsert as a delivery, so a record recreated after a delete is associated with its company again
  def send_rows(connection, api, rows, mapping)
    IntegrationCrmFigures.send_rows(connection, rows, mapping, batch_size: HubspotClient::BATCH) { |batch| send_batch(api, batch, mapping) }
  end

  # ── Won deals in ────────────────────────────────────────────────────────────────────────────────

  # H6, E6, E7 — deals in the won stage changed since the cursor, with their company and owner
  def sync_pass(connection, _run)
    inbound = IntegrationFieldMapping.effective(connection, :inbound)
    [inbound.object, inbound.won_field].each { |name| api_name!(name) }
    fields = inbound.rows.map(&:external_field)
    fields.each { |name| api_name!(name, relationship: true) }
    since = IntegrationCrmWonDeals.cursor(connection, inbound.object)
    api = client(connection)
    own = fields.grep_v(/\./)
    own << "hubspot_owner_id" if fields.any? { |f| f.start_with?("owner.") }
    body = { filterGroups: [{ filters: [{ propertyName: inbound.won_field, operator: "EQ", value: inbound.won_value },
                                        { propertyName: "hs_lastmodifieddate", operator: "GTE", value: (since.to_f * 1000).to_i.to_s }] }],
             sorts: [{ propertyName: "hs_lastmodifieddate", direction: "ASCENDING" }], properties: (own + [inbound.won_field, "hs_lastmodifieddate"]).uniq }
    results = api.search(inbound.object, body)
    related = related_records(api, inbound.object, results, fields)
    deals = results.map do |r|
      props = r["properties"].to_h
      values = IntegrationCrmWonDeals.item_fields(inbound) { |field| value_of(props, r["id"].to_s, field, related) }
      IntegrationCrmWonDeals::Deal.new(external_id: r["id"].to_s, fields: values, modified_at: parse_time(props["hs_lastmodifieddate"]))
    end
    counts = IntegrationCrmWonDeals.store(connection, inbound.object, inbound.object, deals)
    IntegrationCrmReadBack.call(connection, api).merge_into(counts) # crm-two-way-read-back
  end

  # ── Matching helpers ────────────────────────────────────────────────────────────────────────────

  # FM ⑥ — companies answering a match key, by value (≤ 100 values per call): { normalised value => [[id, name]] }.
  # email: a contact with that email, and its primary company. `field` is a checked property name (S5).
  def accounts_by(connection, key, field, values)
    return {} if values.empty?

    api_name!(field)
    api = client(connection)
    if key == "email"
      contacts = values.each_slice(100).flat_map do |batch|
        api.search("contacts", filterGroups: [{ filters: [{ propertyName: "email", operator: "IN", values: batch }] }], properties: %w[email associatedcompanyid])
      end
      company_ids = contacts.filter_map { |c| c.dig("properties", "associatedcompanyid").presence }.uniq
      names = api.batch_read("companies", company_ids, ["name"]).to_h { |c| [c["id"].to_s, c.dig("properties", "name").to_s] }
      return contacts.group_by { |c| c.dig("properties", "email").to_s.downcase }.transform_values do |rows|
        rows.filter_map { |c| (id = c.dig("properties", "associatedcompanyid").presence) && [id.to_s, names[id.to_s].to_s] }.uniq(&:first)
      end
    end

    asked = key == "tax_id" ? values.flat_map { |v| IntegrationMatcher.tax_id_forms(v) }.uniq : values
    asked.each_slice(100).flat_map do |batch|
      api.search("companies", filterGroups: [{ filters: [{ propertyName: field == "Name" ? "name" : field, operator: "IN", values: batch }] }],
                              properties: ["name", field == "Name" ? "name" : field].uniq)
    end.group_by { |c| IntegrationMatcher.normalise(key, c.dig("properties", field == "Name" ? "name" : field)) }
       .transform_values { |rows| rows.map { |c| [c["id"].to_s, c.dig("properties", "name").to_s] }.uniq(&:first) }
  end

  def search_accounts(connection, query)
    client(connection).search("companies", query: query.to_s.first(100), properties: ["name"], sorts: [{ propertyName: "name", direction: "ASCENDING" }])
                      .first(20).map { |c| [c["id"].to_s, c.dig("properties", "name").to_s] }
  end

  # FM ④ — HubSpot's properties of an object in the common shape (nil when the portal has no such object; E14)
  def describe_object(connection, object)
    api_name!(object)
    properties = client(connection).properties(object)
    properties && { "name" => object, "fields" => properties.map { |p| self.class.common_field(p) } }
  end

  def object_installed?(connection)
    installed = describe_object(connection, IntegrationFieldMapping.effective(connection, :outbound).object).present?
    connection.update!(settings: connection.settings_hash.merge("object_installed" => installed, "object_checked_at" => Time.current.iso8601))
    installed
  end

  # A HubSpot property in CapHive's common description (design ① table)
  def self.common_field(prop)
    type = case [prop["type"], prop["fieldType"]]
           in ["number", _] then "double"
           in ["date", _] then "date"
           in ["datetime", _] then "datetime"
           in ["enumeration", "booleancheckbox"] then "boolean"
           in ["enumeration", _] then "picklist"
           in ["string", "textarea"] then "textarea"
           in ["phone_number", _] then "phone"
           else "string"
           end
    read_only = prop.dig("modificationMetadata", "readOnlyValue") == true
    { "name" => prop["name"].to_s, "label" => prop["label"].to_s, "type" => type, "length" => 0, "externalId" => prop["hasUniqueValue"] == true,
      "createable" => !read_only, "updateable" => !read_only, "referenceTo" => [],
      "picklistValues" => Array(prop["options"]).map { |o| { "value" => o["value"].to_s, "label" => o["label"].to_s, "active" => o["hidden"] != true } } }
  end

  # S5 — names reach a URL or a filter only when they are API names
  def api_name!(name, relationship: false)
    pattern = relationship ? IntegrationFieldMapping::INBOUND_NAME : NAME
    raise IntegrationProvider::Rejected.new("bad name", plain: "#{name.to_s.truncate(40)} isn't a HubSpot property name") unless name.to_s.match?(pattern)
  end

  private

  def client(connection) = HubspotClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self))

  # One batch upserted by the unique property (all-or-nothing); records HubSpot created are associated with the LP's
  # company (A2). @return [accepted rows, failure messages]
  def send_batch(api, batch, mapping)
    api_name!(mapping.object)
    api_name!(mapping.external_id_field)
    inputs = batch.map { |row| { id: row.external_id, properties: row.fields.except(mapping.external_id_field) } }
    results = api.batch_upsert(mapping.object, mapping.external_id_field, inputs).index_by { |r| r.dig("properties", mapping.external_id_field).to_s }
    created = batch.filter_map { |row| [results[row.external_id]["id"], row.account_id] if results[row.external_id]&.dig("new") }
    api.associate_companies(mapping.object, created) if created.any? # A2
    [batch.select { |row| results.key?(row.external_id) }, batch.reject { |row| results.key?(row.external_id) }.map { |row| "no answer for #{row.external_id}" }]
  end

  # The deals' companies (only the properties the mapping reads) and the owners, when the mapping reads them
  def related_records(api, object, results, fields)
    company_props = fields.filter_map { |f| f.delete_prefix("company.") if f.start_with?("company.") }
    out = { companies: {}, company_of: {}, owners: {} }
    if company_props.any? && results.any?
      out[:company_of] = api.companies_of(object, results.pluck("id"))
      out[:companies] = api.batch_read("companies", out[:company_of].values.uniq, company_props.uniq)
                           .to_h { |c| [c["id"].to_s, c["properties"].to_h.merge("hs_object_id" => c["id"].to_s)] }
    end
    out[:owners] = api.owners if fields.any? { |f| f.start_with?("owner.") } && results.any?
    out
  end

  def value_of(props, id, field, related)
    scope, name = field.split(".", 2)
    return props[field] unless name

    case scope
    when "company" then related[:companies][related[:company_of][id]]&.dig(name)
    when "owner" then related[:owners][props["hubspot_owner_id"].to_s]&.dig(name)
    end
  end

  def parse_time(value) = value.present? ? Time.zone.parse(value.to_s) : nil

  def token_info(http, token)
    response = http.get("https://api.hubapi.com/oauth/v1/access-tokens/#{CGI.escape(token)}")
    raise IntegrationProvider::Refused.new("token lookup #{response.status}", plain: "HubSpot refused CapHive's access") unless response.status == 200

    JSON.parse(response.body.to_s)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "HubSpot sent an unreadable answer"
  end

  def post_token(http, simulated, **params)
    id, secret = simulated ? [HubspotMockApi::CLIENT_ID, HubspotMockApi::CLIENT_SECRET] : [client_id, client_secret]
    response = http.post(TOKEN_URL, URI.encode_www_form(params.merge(client_id: id, client_secret: secret)),
                         "Content-Type" => "application/x-www-form-urlencoded")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500 || response.status == 429

    raise IntegrationProvider::Refused.new(json["status"].to_s, plain: "HubSpot refused CapHive's access") # X2
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "HubSpot sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :hubspot, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :hubspot, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
