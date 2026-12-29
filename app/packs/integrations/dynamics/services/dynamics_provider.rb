# The Dynamics 365 connector (crm-connectors-hubspot-dynamics ⑤): the org URL entered at Connect (A5, A6), sign-in
# through Microsoft Entra ID for that org only (renewed sessions; Entra rotates the refresh token), CapHive commitment
# figures upserted to a custom table by its alternate key with UpsertMultiple (A3, A4), won opportunities fetched into
# the review list, and accounts matched by the connection's match keys. Real and simulated connections run this same
# code; only the HTTP connection differs. Worked examples DY H8–H12, E9–E13, X7–X11.
class DynamicsProvider < IntegrationProvider
  LOGIN_HOST = "login.microsoftonline.com".freeze
  TENANT = "organizations".freeze # any work or school account (multitenant app)
  ORG_HOST = /\A[a-z0-9][a-z0-9-]{0,62}\.crm\d{0,2}\.dynamics\.com\z/ # S3 — commercial cloud only (A6)
  ORG_HINT = "Enter your Dynamics 365 org URL, like https://yourorg.crm.dynamics.com".freeze
  PUSH_EVENTS = %w[capital_call.approved capital_remittance.paid capital_distribution.approved].freeze
  NAME = IntegrationFieldMapping::NAME
  GUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i
  READ_BATCH = 50 # ids per $filter (or-ed), keeping the URL short
  # Option-set columns take numbers, so CapHive's text and fixed values go only to text columns (design ①)
  COMPATIBLE = IntegrationFieldMappingCheck::COMPATIBLE.merge("text" => %w[string textarea url email phone], "fixed" => %w[string textarea]).freeze
  TYPES = { "String" => "string", "Memo" => "textarea", "Money" => "currency", "Decimal" => "double", "Double" => "double",
            "Integer" => "int", "BigInt" => "int", "Boolean" => "boolean", "Picklist" => "picklist", "State" => "picklist",
            "Status" => "picklist", "Lookup" => "reference", "Customer" => "reference", "Owner" => "reference",
            "Uniqueidentifier" => "id" }.freeze

  DEFAULTS = IntegrationFieldCatalogue::Defaults.new(
    outbound_object: "cap_commitment", external_id_field: "cap_caphiveid",
    outbound: { "account" => "cap_accountid", "fund" => "cap_fund", "folio" => "cap_folio", "currency" => "cap_currency",
                "committed" => "cap_committed", "called" => "cap_called", "paid" => "cap_paid", "unfunded" => "cap_unfunded",
                "distributed" => "cap_distributed", "caphive_url" => "cap_caphiveurl" },
    inbound_object: "opportunity",
    inbound: { "name" => "name", "account" => "parentaccountid.accountid", "account_name" => "parentaccountid.name", "amount" => "actualvalue",
               "close_date" => "actualclosedate", "stage" => "stepname", "owner" => "owninguser.fullname" },
    won_field: "statecode", won_value: "1"
  )

  def key = "dynamics"
  def label = "Dynamics 365"
  def description = "LP figures on a CapHive commitment table; won opportunities to review"
  def capabilities = %i[push_events pull]
  def supported_events = PUSH_EVENTS
  def default_subscriptions = PUSH_EVENTS
  def send_all? = true
  def read_back? = true
  def matching? = true
  def owner_types = ["Entity"]

  # integration-instant-sync — a Power Automate flow calls CapHive when an opportunity is won
  def push_sync? = true

  def push_setup_steps
    [["Create a flow", "Power Automate › Automated cloud flow › Dataverse “When a row is added, modified or deleted” on Opportunities, filtered to statecode eq 1."],
     ["Add an HTTP action", "Method POST, URI = the push address below, header X-CapHive-Token = the token. No body is needed."],
     ["Save and test", "Win an opportunity; CapHive syncs within a minute."]]
  end

  def pass_interval = 60.minutes
  def authorize_host = LOGIN_HOST

  def crm_defaults = DEFAULTS
  def account_object = "account"
  def compatible_types = COMPATIBLE
  def match_field_example = "cap_pan"
  def inbound_currency_hint = "e.g. transactioncurrencyid.isocurrencycode"
  def same_account_on_reconnect? = true

  # The Integrations card asks for the org URL on Connect (A5)
  def connect_prompt = { name: "org_url", label: "Org URL", placeholder: "https://yourorg.crm.dynamics.com" }

  def configured? = client_id.present? && client_secret.present?

  def simulated_default_choice = { "org" => DynamicsMockApi::ORG }
  def simulated_connection_name = "Dynamics 365 · #{DynamicsMockApi::ORG} (simulated)"

  def simulated_consent_text
    { request: "CapHive is requesting access to the simulated Dynamics 365 org #{DynamicsMockApi::ORG}.",
      detail: "CapHive will keep CapHive commitment rows on matched accounts and read won opportunities.", prompt: "Environment" }
  end

  # An account for each of the firm's investors (up to 500), so matching works in a demo straight away
  def simulated_dynamic_seed(connection)
    connection.entity.investors.order(:investor_name).limit(500).pluck(:investor_name).map do |name|
      { "record_type" => "account", "fields" => { "name" => name } }
    end
  end

  # The console's Close as won (H15): what fundraising does in Dynamics 365
  def simulated_deal_type = "opportunity"
  def simulated_win_label = "Close as won"
  def simulated_won?(fields) = fields["statecode"].to_s == "1"
  def simulated_deal_name(fields) = "#{fields['name']} (#{%w[Open Won Lost][fields['statecode'].to_i]})"

  def simulated_win(fields)
    fields.merge("statecode" => "1", "statuscode" => "3", "actualclosedate" => Time.zone.today.iso8601,
                 "actualvalue" => fields["actualvalue"].presence || fields["estimatedvalue"])
  end

  # ── Sign-in ─────────────────────────────────────────────────────────────────────────────────────

  # X7, S3 — the org URL from the Connect form (or the connection's own, on reconnect), checked before any redirect
  def sign_in_extra(params, connection, **)
    return { "org_url" => connection.settings_hash["instance_url"] } if connection

    { "org_url" => self.class.org_url!(params[:org_url]) }
  end

  def self.org_url!(value)
    text = value.to_s.strip.downcase.delete_suffix("/")
    text = "https://#{text}" unless text.include?("://")
    uri = URI.parse(text)
    raise IntegrationProvider::Rejected.new("bad org url", plain: ORG_HINT) unless uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(ORG_HOST) && uri.path.blank?

    "https://#{uri.host}"
  rescue URI::InvalidURIError
    raise IntegrationProvider::Rejected.new("bad org url", plain: ORG_HINT)
  end

  def authorize_url(state:) = authorize_url_for(state:, extra: {})

  def authorize_url_for(state:, extra: {})
    org = self.class.org_url!(extra["org_url"])
    "https://#{LOGIN_HOST}/#{TENANT}/oauth2/v2.0/authorize?#{URI.encode_www_form(client_id:, response_type: 'code', redirect_uri:,
                                                                                 response_mode: 'query', scope: scope_for(org), state:)}"
  end

  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri:)
  end

  # H8 — a token for that org only, then WhoAmI names the org
  def exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri: self.redirect_uri)
    org = simulated ? DynamicsMockApi::ORG_URL : self.class.org_url!(extra["org_url"])
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:, scope: scope_for(org))
    session = Struct.new(:access_token, :instance_url) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    who = DynamicsClient.new(http:, session: session.new(json["access_token"], org)).who_am_i
    org_id = who["OrganizationId"].to_s
    raise IntegrationProvider::Rejected, "Dynamics 365 returned no organisation" unless org_id.match?(/\A[0-9a-f-]{36}\z/i)

    host = URI.parse(org).host
    settings = { "instance_url" => org, "granted_scopes" => json["scope"].to_s.split, "cursors" => {} }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: org_id, external_account_name: host, name: "Dynamics 365 · #{host}#{' (simulated)' if simulated}".truncate(100),
              settings:)
  end

  # Used by IntegrationOauthSession to renew (E10, X8); Entra's answer carries a new refresh token
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, scope: scope_for(connection.settings_hash["instance_url"]), **params)
  end

  def scope_for(org) = "#{org}/.default offline_access"

  # ── Figures out ─────────────────────────────────────────────────────────────────────────────────

  # H9, H10, E9, X9, X10 — changed commitments upserted by the alternate key; the account as a lookup binding
  def deliver_event(connection, payload)
    api = client(connection)
    IntegrationCrmFigures.deliver(connection, payload, batch_size: DynamicsClient::BATCH) { |batch, mapping| send_batch(api, batch, mapping) }
  end

  # ── Read back (crm-two-way-read-back): accounts still there; rows edited or deleted in Dynamics 365 put right ──

  # RB E4, E5 — accounts by accountid (≤ 50 a query). A deleted account isn't answered; a merged one is (Dataverse's
  # merge deactivates the subordinate account and sets `merged`), so it counts as gone too. Account ids are GUIDs:
  # anything else can't be asked about, so it is kept (never unmatched on a technicality).
  def existing_account_ids(_connection, api, ids)
    guids, other = ids.partition { |id| id.to_s.match?(GUID) }
    found = guids.each_slice(READ_BATCH).flat_map do |batch|
      api.query("accounts", select: %w[accountid merged], filter: batch.map { |id| "accountid eq #{id.downcase}" }.join(" or "))
         .reject { |r| r["merged"] == true }.map { |r| r["accountid"].to_s.downcase }
    end.to_set
    other + guids.select { |id| found.include?(id.downcase) }
  end

  # RB H1, H2 — the custom table's rows by the alternate key column (≤ 50 a query), only the mapped columns. The
  # account lookup is read as _<column>_value (Dataverse's rule) and handed back under the column's own name; money
  # comes back as a number.
  def read_back_records(_connection, api, mapping, external_ids)
    account = mapping.field_for("account")
    columns = ([mapping.external_id_field] + mapping.rows.map(&:external_field)).uniq
    ([mapping.object] + columns).each { |name| api_name!(name) }
    select = columns.map { |column| column == account ? "_#{column}_value" : column }
    set = api.entity_set(mapping.object)
    external_ids.each_slice(READ_BATCH).flat_map do |batch|
      api.query(set, select:, filter: any_of(mapping.external_id_field, batch))
    end.to_h { |r| [r[mapping.external_id_field].to_s, account ? r.merge(account => r["_#{account}_value"]) : r] }
  end

  # RB H1, H2 — the same UpsertMultiple as a delivery
  def send_rows(connection, api, rows, mapping)
    IntegrationCrmFigures.send_rows(connection, rows, mapping, batch_size: DynamicsClient::BATCH) { |batch| send_batch(api, batch, mapping) }
  end

  # ── Won opportunities in ────────────────────────────────────────────────────────────────────────

  # H11, E12, E13 — rows matching the won rule changed since the cursor, with their account and owner
  def sync_pass(connection, _run)
    inbound = IntegrationFieldMapping.effective(connection, :inbound)
    [inbound.object, inbound.won_field].each { |name| api_name!(name) }
    fields = inbound.rows.map(&:external_field)
    fields.each { |name| api_name!(name, relationship: true) }
    since = IntegrationCrmWonDeals.cursor(connection, inbound.object)
    api = client(connection)
    primary = "#{inbound.object}id"
    select = ([primary] + fields.grep_v(/\./) + ["modifiedon"]).uniq
    expand = fields.grep(/\./).map { |f| f.split(".", 2) }.group_by(&:first)
                   .map { |nav, pairs| "#{nav}($select=#{pairs.map(&:last).uniq.join(',')})" }.join(",")
    filter = "#{inbound.won_field} eq #{literal(inbound.won_value)} and modifiedon ge #{since.utc.iso8601}"
    rows = api.query(api.entity_set(inbound.object), select:, filter:, orderby: "modifiedon asc", expand:)
    deals = rows.map do |row|
      values = IntegrationCrmWonDeals.item_fields(inbound) do |field|
        nav, name = field.split(".", 2)
        name ? row[nav]&.dig(name) : row[field]
      end
      IntegrationCrmWonDeals::Deal.new(external_id: row[primary].to_s, fields: values, modified_at: row["modifiedon"] && Time.zone.parse(row["modifiedon"]))
    end
    counts = IntegrationCrmWonDeals.store(connection, inbound.object, inbound.object, deals)
    IntegrationCrmReadBack.call(connection, api).merge_into(counts) # crm-two-way-read-back
  end

  # ── Matching helpers ────────────────────────────────────────────────────────────────────────────

  # FM ⑥ — accounts answering a match key, by value (≤ 100 values per call): { normalised value => [[id, name]] }.
  # email: a contact with that email, and its parent account. `field` is a checked column name (S5).
  def accounts_by(connection, key, field, values)
    return {} if values.empty?

    column = field == "Name" ? "name" : field
    api_name!(column)
    api = client(connection)
    if key == "email"
      rows = values.each_slice(50).flat_map do |batch|
        api.query("contacts", select: %w[emailaddress1 _parentcustomerid_value], filter: any_of("emailaddress1", batch))
      end
      return rows.group_by { |r| r["emailaddress1"].to_s.downcase }.transform_values do |list|
        list.filter_map { |r| (id = r["_parentcustomerid_value"].presence) && [id, r["_parentcustomerid_value@#{DynamicsMockApi::FORMATTED}"].to_s] }.uniq(&:first)
      end
    end

    asked = key == "tax_id" ? values.flat_map { |v| IntegrationMatcher.tax_id_forms(v) }.uniq : values
    asked.each_slice(50).flat_map do |batch|
      api.query("accounts", select: ["accountid", "name", column].uniq, filter: any_of(column, batch))
    end.group_by { |r| IntegrationMatcher.normalise(key, r[column]) }.transform_values { |list| list.map { |r| [r["accountid"], r["name"].to_s] }.uniq(&:first) }
  end

  def search_accounts(connection, query)
    client(connection).query("accounts", select: %w[accountid name], filter: "contains(name,#{DynamicsClient.quote(query.to_s.first(100))})",
                                         orderby: "name asc", top: 20).map { |r| [r["accountid"], r["name"].to_s] }
  end

  # FM ④ — the table's columns in the common shape (nil when the org has no such table; E15)
  def describe_object(connection, object)
    api_name!(object)
    entity = client(connection).entity(object)
    return nil unless entity

    keys = Array(entity["Keys"]).flat_map { |k| Array(k["KeyAttributes"]) }
    fields = Array(entity["Attributes"]).map { |a| self.class.common_field(a, keys) }
    { "name" => object, "fields" => fields }
  end

  def object_installed?(connection)
    installed = describe_object(connection, IntegrationFieldMapping.effective(connection, :outbound).object).present?
    connection.update!(settings: connection.settings_hash.merge("object_installed" => installed, "object_checked_at" => Time.current.iso8601))
    installed
  end

  # A Dataverse column in CapHive's common description (design ① table). A lookup's target is read inbound through
  # its navigation property (parentaccountid.accountid, parentaccountid.name).
  def self.common_field(attr, keys)
    name = attr["LogicalName"].to_s
    type = TYPES.fetch(attr["AttributeType"].to_s, "string")
    type = "date" if attr["AttributeType"] == "DateTime" && attr["Format"] == "DateOnly"
    type = "datetime" if attr["AttributeType"] == "DateTime" && attr["Format"] != "DateOnly"
    label = attr.dig("DisplayName", "UserLocalizedLabel", "Label").presence || name
    { "name" => name, "label" => label, "type" => type, "length" => attr["MaxLength"].to_i, "externalId" => keys.include?(name),
      "createable" => attr["IsValidForCreate"] == true, "updateable" => attr["IsValidForUpdate"] == true,
      "referenceTo" => Array(attr["Targets"]).map { |t| t == "account" ? "Account" : t },
      "picklistValues" => Array(attr.dig("OptionSet", "Options")).map do |o|
        { "value" => o["Value"].to_s, "label" => o.dig("Label", "UserLocalizedLabel", "Label").to_s, "active" => true }
      end }
  end

  # S5 — names reach a URL or a filter only when they are API names
  def api_name!(name, relationship: false)
    pattern = relationship ? IntegrationFieldMapping::INBOUND_NAME : NAME
    raise IntegrationProvider::Rejected.new("bad name", plain: "#{name.to_s.truncate(40)} isn't a Dynamics 365 column name") unless name.to_s.match?(pattern)
  end

  private

  def client(connection) = DynamicsClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self))

  # One UpsertMultiple by the alternate key (all-or-nothing); the account as a lookup binding.
  # @return [accepted rows, failure messages]
  def send_batch(api, batch, mapping)
    api_name!(mapping.object)
    account = mapping.field_for("account")
    api_name!(account) if account
    account_set = api.entity_set("account") if account
    targets = batch.map do |row|
      fields = row.fields.dup
      fields["#{account}@odata.bind"] = "/#{account_set}(#{fields.delete(account)})" if account && fields[account].present?
      fields
    end
    api.upsert_multiple(mapping.object, targets)
    [batch, []]
  end

  def any_of(column, values) = values.map { |v| "#{column} eq #{DynamicsClient.quote(v)}" }.join(" or ")

  # Numbers and booleans as they are (statecode eq 1); anything else quoted
  def literal(value) = value.to_s.match?(/\A(-?\d+(\.\d+)?|true|false)\z/) ? value.to_s : DynamicsClient.quote(value)

  def post_token(http, simulated, **params)
    id, secret = simulated ? [DynamicsMockApi::CLIENT_ID, DynamicsMockApi::CLIENT_SECRET] : [client_id, client_secret]
    response = http.post("https://#{LOGIN_HOST}/#{TENANT}/oauth2/v2.0/token", URI.encode_www_form(params.merge(client_id: id, client_secret: secret)),
                         "Content-Type" => "application/x-www-form-urlencoded")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500 || response.status == 429

    raise IntegrationProvider::Refused.new(json["error"].to_s, plain: "Dynamics 365 refused CapHive's access") # X8
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Microsoft sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :dynamics, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :dynamics, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
