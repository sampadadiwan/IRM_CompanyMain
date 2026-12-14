# The Salesforce connector (salesforce-connector cards ①③⑥): sign-in (OAuth web-server flow, renewed
# sessions), CapHive commitment figures pushed for matched investors on M1's events and on Send all
# figures, and won opportunities fetched into the review list. Real and simulated connections run this
# same code; only the HTTP connection differs.
class SalesforceProvider < IntegrationProvider
  LOGIN_HOST = "login.salesforce.com".freeze
  INSTANCE_HOST = /\A[a-z0-9-]+(?:\.[a-z0-9-]+)*\.my\.salesforce\.com\z/
  SCOPES = "api refresh_token".freeze
  API_LOW = 0.10
  PUSH_EVENTS = %w[capital_call.approved capital_remittance.paid capital_distribution.approved].freeze

  def key = "salesforce"
  def label = "Salesforce"
  def description = "LP figures on Accounts; won opportunities to review"
  def capabilities = %i[push_events pull]
  def supported_events = PUSH_EVENTS
  def default_subscriptions = PUSH_EVENTS
  def send_all? = true
  def read_back? = true
  def matching? = true
  def owner_types = ["Entity"]

  # integration-instant-sync — a record-triggered Flow calls CapHive when an opportunity is won
  def push_sync? = true

  def push_setup_steps
    [["Create a named credential", "Setup › Named Credentials › New: URL = the push address below; add a custom header X-CapHive-Token with the token."],
     ["Create a Flow", "Setup › Flows › New › Record-Triggered Flow on Opportunity, when IsWon becomes true."],
     ["Add an HTTP callout", "Action › Create HTTP Callout › POST to the named credential. No body is needed."]]
  end

  def pass_interval = 60.minutes
  def authorize_host = LOGIN_HOST

  def configured? = client_id.present? && client_secret.present?

  def simulated_default_choice = { "org" => "Simulated org" }
  def simulated_connection_name = "Salesforce · #{SalesforceMockApi::INSTANCE} (simulated)"

  def simulated_consent_text
    { request: "CapHive is requesting access to the Simulated org Salesforce org.",
      detail: "CapHive will keep CapHive commitment records on matched Accounts and read won opportunities.", prompt: "Org" }
  end

  # An Account for each of the firm's investors (up to 500), so matching works in a demo straight away
  def simulated_dynamic_seed(connection)
    connection.entity.investors.order(:investor_name).limit(500).pluck(:investor_name).map do |name|
      { "record_type" => "Account", "fields" => { "Name" => name, "Type" => "Investor" } }
    end
  end

  def authorize_url(state:)
    "https://#{LOGIN_HOST}/services/oauth2/authorize?#{URI.encode_www_form(response_type: 'code', client_id:, redirect_uri:, state:, scope: SCOPES)}"
  end

  # H8 — the grant names the org by its host; the instance must be a Salesforce host (security item 15)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:)
    instance = URI.parse(json["instance_url"].to_s)
    allowed = simulated ? instance.host == SalesforceMockApi::INSTANCE : instance.host.to_s.match?(INSTANCE_HOST)
    raise IntegrationProvider::Rejected, "Salesforce returned an unexpected instance" unless instance.is_a?(URI::HTTPS) && allowed

    org = json["id"].to_s.split("/")[-2].to_s
    settings = { "instance_url" => "https://#{instance.host}", "granted_scopes" => json["scope"].to_s.split, "cursors" => {} }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: org, external_account_name: simulated ? "Simulated org" : "Org #{org}",
              name: "Salesforce · #{instance.host}#{' (simulated)' if simulated}".truncate(100), settings:)
  end

  # Used by IntegrationOauthSession to renew (E17, X9)
  def token_request(connection, **params)
    post_token(http_for(connection), connection.simulated?, **params)
  end

  def revoke(connection)
    token = connection.credentials_hash["refresh_token"].presence || connection.credentials_hash["access_token"]
    http_for(connection).post("https://#{LOGIN_HOST}/services/oauth2/revoke", URI.encode_www_form(token:),
                              "Content-Type" => "application/x-www-form-urlencoded")
    true
  end

  # ── ③ Figures out ───────────────────────────────────────────────────────────────────────────────

  # H9–H11, E15, E16, X10, X11 — the commitments the event touches, sent only when changed
  def deliver_event(connection, payload)
    rows, not_matched = SalesforceCommitmentRows.for(connection, commitments_for(connection, payload))
    mapping = IntegrationFieldMapping.effective(connection, :outbound)
    # Links are per object (FM D9): records sent to an earlier object don't count, and a commitment's
    # link to the Opportunity it came from (accept) isn't a sent record
    links = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "CapitalCommitment", external_type: mapping.object,
                                        local_id: rows.map(&:commitment_id)).index_by(&:local_id)
    # salesforce-two-way-sync H4 — Resend all figures ignores what was sent before
    changed = payload["force"] ? rows : rows.select { |row| links[row.commitment_id].nil? || links[row.commitment_id].changed?(row.fingerprint) }
    api = client(connection)
    failures = changed.each_slice(SalesforceClient::BATCH).flat_map { |batch| send_batch(connection, api, batch, mapping) }
    store_usage(connection, api)
    counts = { written: changed.size - failures.size, skipped: rows.size - changed.size, failed: failures.size,
               detail: ("#{not_matched} not matched" if not_matched.positive?) }
    raise IntegrationProvider::Rejected.new(failures.first, plain: "#{failures.size} of #{changed.size} failed: #{failures.first}", counts:) if failures.any?

    counts
  end

  # ── ⑥ Won opportunities in ──────────────────────────────────────────────────────────────────────

  # H12, H13, E18, E20, E21 — opportunities won since the cursor, into the review list
  def sync_pass(connection, _run)
    guard_api_usage!(connection)
    cursor = connection.settings_hash.dig("cursors", "Opportunity").presence || connection.connected_at.utc.iso8601
    api = client(connection)
    inbound = IntegrationFieldMapping.effective(connection, :inbound)
    records = api.query(won_query(Time.zone.parse(cursor), inbound))
    store_usage(connection, api)
    counts = { read: records.size, written: 0, skipped: 0, failed: 0 }
    new_items = 0
    records.each do |record|
      outcome = IntegrationReviewItem.upsert_from!(connection, "Opportunity", record["Id"], opportunity_fields(record, inbound))
      outcome == :unchanged ? counts[:skipped] += 1 : counts[:written] += 1
      new_items += 1 if %i[new returned].include?(outcome)
    end
    advance_cursor(connection, records)
    connection.notify_new_items!(new_items) if new_items.positive? # H13
    # salesforce-two-way-sync — Accounts still there; figures edited in Salesforce put right
    read_back = IntegrationCrmReadBack.call(connection, api)
    store_usage(connection, api)
    read_back.merge_into(counts)
  end

  # ── Read back hooks (IntegrationCrmReadBack; salesforce-two-way-sync D2–D4), ≤ 200 Ids a query ──

  # D2 — a deleted or merged-away Account is not returned by Id
  def existing_account_ids(_connection, api, ids)
    ids.each_slice(SalesforceClient::BATCH).flat_map do |batch|
      api.query("SELECT Id FROM Account WHERE Id IN (#{batch.map { |id| SalesforceSoql.quote(id) }.join(', ')})").map { |r| r["Id"] }
    end
  end

  # D3 — the external id and the mapped fields of the records CapHive sent, by external id
  def read_back_records(_connection, api, mapping, external_ids)
    fields = ([mapping.external_id_field] + mapping.rows.map(&:external_field)).uniq
    soql_name!(mapping.object)
    fields.each { |f| soql_name!(f) }
    external_ids.each_slice(SalesforceClient::BATCH).flat_map do |batch|
      api.query("SELECT #{fields.join(', ')} FROM #{mapping.object} WHERE #{mapping.external_id_field} IN (#{batch.map { |id| SalesforceSoql.quote(id) }.join(', ')})")
    end.index_by { |r| r[mapping.external_id_field].to_s }
  end

  # Salesforce keeps its own rows (SalesforceCommitmentRows reads the effective mapping itself)
  def read_back_rows(connection, scope, _mapping) = SalesforceCommitmentRows.for(connection, scope)

  # D4 — sends rows (≤ 200 a request) and remembers the accepted ones; returns the failure messages
  def send_rows(connection, api, rows, mapping)
    rows.each_slice(SalesforceClient::BATCH).flat_map { |batch| send_batch(connection, api, batch, mapping) }
  end

  # ── ② Matching helpers ──────────────────────────────────────────────────────────────────────────

  # Accounts with exactly these names (≤ 100 per call): { name => [ids] }
  def accounts_named(connection, names) = accounts_by(connection, "name", "Name", names).transform_values { |rows| rows.map(&:first) }

  # FM ⑥ — Accounts answering a match key, by value (≤ 100 values per call): { normalised value => [[id, name]] }.
  # name / external_id: an Account field equals the value; tax_id: an Account field holds the value in any
  # written form (asked for in each, compared letters-and-digits only, FM D7); email: a Contact on the Account
  # has that email. `field` is a checked API name (FM D5).
  def accounts_by(connection, key, field, values)
    return {} if values.empty?

    soql_name!(field)
    api = client(connection)
    case key
    when "email"
      soql = "SELECT AccountId, Account.Name, Email FROM Contact WHERE Email IN (#{values.first(100).map { |v| SalesforceSoql.quote(v) }.join(', ')})"
      api.query(soql).group_by { |r| r["Email"].to_s.downcase }
         .transform_values { |rows| rows.select { |r| r["AccountId"] }.map { |r| [r["AccountId"], r.dig("Account", "Name").to_s] }.uniq(&:first) }
    else
      asked = key == "tax_id" ? values.flat_map { |v| IntegrationMatcher.tax_id_forms(v) }.uniq : values
      asked.each_slice(100).flat_map do |batch|
        select = field == "Name" ? "Id, Name" : "Id, Name, #{field}"
        api.query("SELECT #{select} FROM Account WHERE #{field} IN (#{batch.map { |v| SalesforceSoql.quote(v) }.join(', ')})")
      end.group_by { |r| IntegrationMatcher.normalise(key, r[field]) }.transform_values { |rows| rows.map { |r| [r["Id"], r["Name"].to_s] }.uniq(&:first) }
    end
  end

  def search_accounts(connection, query)
    soql = "SELECT Id, Name FROM Account WHERE Name LIKE #{SalesforceSoql.like(query.to_s.first(100))} ORDER BY Name ASC LIMIT 20"
    client(connection).query(soql).map { |r| [r["Id"], r["Name"]] }
  end

  # FM ④ — Salesforce's description of an object (nil when the org has no such object)
  def describe_object(connection, object) = client(connection).describe(object)

  # Whether the object figures go to (CapHive's, or the fund's own) exists in the org (cached for the tab)
  def object_installed?(connection)
    installed = client(connection).describe(IntegrationFieldMapping.effective(connection, :outbound).object).present?
    connection.update!(settings: connection.settings_hash.merge("object_installed" => installed, "object_checked_at" => Time.current.iso8601))
    installed
  end

  # Review item fields (the same names whatever the mapping); text cut to Salesforce's own limits
  ITEM_FIELDS = { "name" => ["name", 120], "account" => ["account_id", nil], "account_name" => ["account_name", 255], "amount" => ["amount", nil],
                  "currency" => ["currency", nil], "close_date" => ["close_date", nil], "stage" => ["stage", nil], "owner" => ["owner", 121] }.freeze

  # FM D5 — names go into SOQL only when they are API names, checked here too (not only on save)
  def soql_name!(name, relationship: false)
    pattern = relationship ? IntegrationFieldMapping::INBOUND_NAME : IntegrationFieldMapping::NAME
    raise IntegrationProvider::Rejected.new("bad name", plain: "#{name.to_s.truncate(40)} isn't a Salesforce field name") unless name.to_s.match?(pattern)
  end

  private

  def client(connection) = SalesforceClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self))

  def commitments_for(connection, payload)
    firm = CapitalCommitment.where(entity_id: connection.entity_id)
    case payload["event"]
    when "capital_remittance.paid" then firm.where(id: CapitalRemittance.where(id: payload.dig("trigger", "id"), entity_id: connection.entity_id).select(:capital_commitment_id))
    when "figures.all" then firm
    else firm.where(fund_id: payload.dig("fund", "id"))
    end
  end

  # One request per ≤ 200 rows; the rows Salesforce accepted are remembered in one statement
  def send_batch(connection, api, batch, mapping)
    results = api.upsert(mapping.object, mapping.external_id_field, batch.map(&:fields))
    accepted = []
    failures = batch.zip(Array(results)).filter_map do |row, result|
      next "no answer for #{row.external_id}" unless result
      next Array(result["errors"]).first&.dig("message").to_s.presence || "failed" unless result["success"]

      accepted << row
      nil
    end
    remember(connection, accepted, mapping.object)
    failures
  end

  # E15 — the fingerprint of what was sent, so unchanged figures aren't sent again (origin caphive: E6)
  def remember(connection, rows, object)
    return if rows.empty?

    now = Time.current
    attrs = rows.map do |row|
      { entity_id: connection.entity_id, integration_connection_id: connection.id, local_type: "CapitalCommitment", local_id: row.commitment_id,
        external_type: object, external_id: row.external_id, origin: "caphive", fingerprint: row.fingerprint,
        last_synced_at: now, created_at: now, updated_at: now }
    end
    unique = IntegrationRecordLink.connection.adapter_name.match?(/mysql/i) ? {} : { unique_by: :idx_integration_links_on_local }
    IntegrationRecordLink.upsert_all(attrs, update_only: %i[fingerprint last_synced_at], **unique)
  end

  # FM ⑦ — the inbound mapping's object, fields and won rule (defaults: today's Opportunity query). Names are
  # checked API names (FM D5); the won value is quoted unless it is a boolean.
  def won_query(since, inbound)
    fields = (["Id"] + inbound.rows.map(&:external_field) + [inbound.won_field, "SystemModstamp"]).uniq
    soql_name!(inbound.object)
    soql_name!(inbound.won_field)
    fields.each { |f| soql_name!(f, relationship: true) }
    value = %w[true false].include?(inbound.won_value.to_s) ? inbound.won_value : SalesforceSoql.quote(inbound.won_value)
    "SELECT #{fields.join(', ')} FROM #{inbound.object} " \
      "WHERE #{inbound.won_field} = #{value} AND SystemModstamp >= #{SalesforceSoql.datetime(since)} ORDER BY SystemModstamp ASC"
  end

  def opportunity_fields(record, inbound)
    ITEM_FIELDS.each_with_object({}) do |(key, (item_key, limit)), out|
      field = inbound.field_for(key)
      value = field && record.dig(*field.split("."))
      out[item_key] = limit ? value.to_s.first(limit) : value
    end
  end

  # E21 — the cursor moves to the newest change seen (inclusive next time; items de-duplicate)
  def advance_cursor(connection, records)
    newest = records.filter_map { |r| r["SystemModstamp"] }.max_by { |s| Time.zone.parse(s) }
    return unless newest

    cursors = connection.reload.settings_hash.fetch("cursors", {}).merge("Opportunity" => Time.zone.parse(newest).utc.iso8601(3))
    connection.update!(settings: connection.settings_hash.merge("cursors" => cursors))
  end

  # E18 — leave room for the firm's other Salesforce work
  def guard_api_usage!(connection)
    usage = connection.settings_hash["api_usage"]
    return unless usage.is_a?(Hash) && usage["max"].to_i.positive?

    left = 1 - (usage["used"].to_f / usage["max"])
    return if left >= API_LOW

    raise IntegrationProvider::Skip.new("api limit", plain: "Salesforce API limit low (#{(left * 100).round}% left)")
  end

  # D8 — the org's API usage from the last answer (Sforce-Limit-Info), for the next fetch's guard
  def store_usage(connection, api)
    return unless api.usage

    connection.reload.update_columns(settings: connection.settings_hash.merge("api_usage" => api.usage), updated_at: Time.current)
  end

  def post_token(http, simulated, **params)
    id, secret = simulated ? [SalesforceMockApi::CLIENT_ID, SalesforceMockApi::CLIENT_SECRET] : [client_id, client_secret]
    response = http.post("https://#{LOGIN_HOST}/services/oauth2/token", URI.encode_www_form(params.merge(client_id: id, client_secret: secret)),
                         "Content-Type" => "application/x-www-form-urlencoded")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500

    raise IntegrationProvider::Refused.new(json["error"].to_s, plain: "Salesforce refused CapHive's access") # X9
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "Salesforce sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  cattr_accessor :test_credentials

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :salesforce, :client_id)
  def client_secret = test_value(:client_secret) || Rails.application.credentials.dig(:integrations, :salesforce, :client_secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
