# frozen_string_literal: true

# HubSpot and Dynamics 365 connectors and their simulators (openspec/changes/crm-connectors-hubspot-dynamics/
# business-rules.md). One set of steps for both CRMs: {crm} is "HubSpot" or "Dynamics 365", and CRM_SPECS says what
# each calls its records and fields. Reused: integrations_steps.rb (integration_entity, rack_browser, alerts_for,
# "the connection … is …"), integrations_salesforce_steps.rb (showcase calls and payments),
# integrations_field_mapping_steps.rb (mapping_params, suggestions_by), integrations_showcase_steps.rb.

ParameterType(name: "crm", regexp: /HubSpot|Dynamics 365/, transformer: ->(label) { label })

module IntegrationsCrmSteps
  CRM_SPECS = {
    "HubSpot" => { key: "hubspot", account: "companies", account_name: "name", deal: "deals", deal_name: "dealname",
                   object: "p_caphive_commitment", id_field: "caphive_id", paid: "paid", unfunded: "unfunded", url: "caphive_url",
                   account_link: "associatedcompanyid", figures_url: "%/batch/upsert", token_url: "%/oauth/v1/token%",
                   deal_query_url: "%/crm/v3/objects/deals/search%", account_word: "company" },
    "Dynamics 365" => { key: "dynamics", account: "account", account_name: "name", deal: "opportunity", deal_name: "name",
                        object: "cap_commitment", id_field: "cap_caphiveid", paid: "cap_paid", unfunded: "cap_unfunded", url: "cap_caphiveurl",
                        account_link: "cap_accountid", figures_url: "%UpsertMultiple%", token_url: "%/oauth2/v2.0/token%",
                        deal_query_url: "%/api/data/v9.2/opportunities?%", account_word: "account" }
  }.freeze

  def crm_spec(label) = CRM_SPECS.fetch(label)

  def crm_connection(label)
    @crm_connections ||= {}
    @crm_connections[label]&.reload
  end

  def crm_records(label, type) = crm_connection(label).integration_simulated_records.live.of_type(type)
  def crm_calls(label) = crm_connection(label).integration_simulated_api_calls.order(:id)
  def crm_deliveries(label) = crm_connection(label).integration_sync_runs.where(kind: "event_delivery").order(:id)
  def crm_passes(label) = crm_connection(label).integration_sync_runs.where(kind: "pass").order(:id)

  def crm_account(label, name)
    spec = crm_spec(label)
    crm_records(label, spec[:account]).find { |r| r.fields[spec[:account_name]] == name } || raise("no #{label} account #{name}")
  end

  def crm_deal(label, name)
    spec = crm_spec(label)
    crm_records(label, spec[:deal]).find { |r| r.fields[spec[:deal_name]] == name } || raise("no #{label} deal #{name}")
  end

  def crm_match(label, names)
    connection = crm_connection(label)
    Investor.where(entity_id: integration_entity.id, investor_name: names).find_each do |investor|
      IntegrationRecordLink.link!(connection, investor, external_type: "Account", external_id: crm_account(label, investor.investor_name).external_id,
                                                        origin: "external")
    end
  end

  # A won deal as each CRM marks it, keeping its close date
  def crm_win(label, record)
    won = label == "HubSpot" ? { "dealstage" => "closedwon" } : { "statecode" => "1", "statuscode" => "3", "actualclosedate" => record.fields["estimatedclosedate"] }
    record.update!(fields: record.fields.merge(won).compact)
  end

  def crm_review_item(label, name) = crm_connection(label).integration_review_items.find { |i| i.fields["name"] == name }

  def crm_post(session, method, path, params = {})
    if session.is_a?(ActionDispatch::Integration::Session)
      session.public_send(method, path, params:)
      [session.response.status, session.response.body]
    else
      session.public_send(method, path, params)
      [session.last_response.status, session.last_response.body]
    end
  end

  def crm_other_session(role, other_firm: false)
    entity = if other_firm
               FactoryBot.create(:entity, entity_type: "Investment Fund").tap { |e| set_entity_flag(e, :enable_integrations) }
             else
               integration_entity
             end
    user = FactoryBot.create(:user, entity:)
    user.add_role role
    session = ActionDispatch::Integration::Session.new(Rails.application)
    integration_sign_in(session, user)
    session
  end
end
World(IntegrationsCrmSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

# Reuses the showcase's simulated connection when the showcase has one
Given("my entity has a simulated {crm} connection") do |label|
  key = crm_spec(label)[:key]
  @crm_connections ||= {}
  @crm_connections[label] = IntegrationConnection.where(entity_id: integration_entity.id, provider: key).not_disconnected.find(&:simulated?) ||
                            IntegrationSimulation.new(execute: true, out: StringIO.new).connect(key, integration_entity.id).connection
end

Given("{crm} is not set up in this region") do |label|
  crm_spec(label)[:key] == "hubspot" ? HubspotProvider.test_credentials = nil : DynamicsProvider.test_credentials = nil
end

Given("all showcase LPs are matched to their {crm} accounts") do |label|
  crm_match(label, showcase_lp_names)
end

Given("all showcase LPs but {string} are matched to their {crm} accounts") do |left_out, label|
  crm_match(label, showcase_lp_names - [left_out])
end

Given("all {crm} figures were sent") do |label|
  IntegrationSendAll.call(crm_connection(label), @user)
end

Given("the {crm} deal {string} is won") do |label, name|
  crm_win(label, crm_deal(label, name))
end

Given("the {crm} deal {string} is still open") do |label, name|
  record = crm_deal(label, name)
  open = label == "HubSpot" ? record.fields["dealstage"] != "closedwon" : record.fields["statecode"].to_s == "0"
  expect(open).to be(true)
end

Given("{int} {crm} deals are won") do |count, label|
  connection = crm_connection(label)
  spec = crm_spec(label)
  account = crm_account(label, "Zeta Capital")
  now = Time.current
  rows = Array.new(count) do |i|
    fields = if label == "HubSpot"
               { "dealname" => "Deal #{i + 1}", "amount" => "1000000", "dealstage" => "closedwon", "closedate" => "2026-12-01",
                 "associatedcompanyid" => account.external_id, "hubspot_owner_id" => "81500001" }
             else
               { "name" => "Deal #{i + 1}", "actualvalue" => "1000000", "statecode" => "1", "statuscode" => "3", "actualclosedate" => "2026-12-01",
                 "parentaccountid" => account.external_id, "owninguser" => "a5000000-0000-4000-8000-000000000001" }
             end
    { entity_id: connection.entity_id, integration_connection_id: connection.id, record_type: spec[:deal],
      external_id: IntegrationSimulatorSchema.for(spec[:key]).new_external_id(spec[:deal]), origin: "seed",
      created_at: now, updated_at: now + i.seconds, fields: }
  end
  IntegrationSimulatedRecord.insert_all!(rows)
end

Given("the {crm} access token has expired") do |label|
  connection = crm_connection(label)
  connection.update!(settings: connection.settings_hash.merge("simulated_expired_token" => connection.credentials_hash["access_token"]))
end

Given("the simulated {crm} answers {string} on the next call") do |label, kind|
  IntegrationSimulatorFault.set!(crm_connection(label), kind:, scope: "next")
end

Given("the simulated {crm} answers {string} on every call") do |label, kind|
  IntegrationSimulatorFault.set!(crm_connection(label), kind:, scope: "every")
end

Given("the simulated {crm} rejects field {string} on the next call") do |label, field|
  IntegrationSimulatorFault.set!(crm_connection(label), kind: "field_rejected", scope: "next", field:)
end

Given("the {crm} system doesn't have the CapHive commitment object") do |label|
  connection = crm_connection(label)
  connection.update!(settings: connection.settings_hash.merge("simulated_missing_objects" => [crm_spec(label)[:object]]))
end

Given("the HubSpot portal hasn't granted every scope") do
  connection = crm_connection("HubSpot")
  connection.update!(settings: connection.settings_hash.merge("simulated_missing_scopes" => ["crm.objects.deals.read"]))
end

Given(/^showcase LPs (\d+) to (\d+) have their tax id in their (HubSpot|Dynamics 365) account's "([^"]*)"$/) do |from, to, label, field|
  (from.to_i..to.to_i).each do |n|
    name = format("Showcase LP %02d", n)
    record = crm_account(label, name)
    tax = InvestorKyc.where(investor: Investor.find_by!(entity_id: integration_entity.id, investor_name: name), verified: true).last&.PAN
    record.update!(fields: record.fields.merge(field => tax))
  end
end

Given(/^the (HubSpot|Dynamics 365) match keys are tax id in "([^"]*)", then name$/) do |label, field|
  IntegrationFieldMapping.save_settings!(crm_connection(label), "match_keys" => [{ "key" => "tax_id", "field" => field }, { "key" => "name" }])
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

When("I click {string} on the {crm} connection") do |button, label|
  visit integration_connection_path(crm_connection(label))
  click_button button
end

When("I click Sync now on the {crm} connection") do |label|
  visit integration_connection_path(crm_connection(label))
  click_button "Sync now"
end

When(/^a (HubSpot|Dynamics 365) pass (?:runs|ran)$/) do |label|
  IntegrationPassJob.perform_now(crm_connection(label).id, "manual", @user.id)
end

When("I suggest matches on the {crm} connection") do |label|
  visit integration_connection_matches_path(crm_connection(label))
  click_button "integration_suggest_matches"
end

When("I confirm the {crm} suggestions") do |_label|
  click_button "integration_confirm_matches"
end

When("I save a {crm} mapping with {string} in {string}") do |label, figure, field|
  spec = crm_spec(label)
  connection = crm_connection(label)
  rows = [[outbound_key("Paid"), spec[:paid]], [outbound_key("Fund"), label == "HubSpot" ? "fund" : "cap_fund"]]
  rows = rows.reject { |key, _| key == outbound_key(figure) } + [[outbound_key(figure), field]]
  @mapping_status, @mapping_body = crm_post(rack_browser, :post, save_integration_connection_field_mappings_path(connection),
                                            mapping_params(spec[:object], spec[:id_field], rows))
end

When("I load the fields of {string} on the {crm} Fields tab") do |object, label|
  visit integration_connection_field_mappings_path(crm_connection(label))
  fill_in "integration_fields_object", with: object
  click_button "integration_fields_load"
end

When("I open the Fields tab of the {crm} connection") do |label|
  visit integration_connection_field_mappings_path(crm_connection(label))
end

When("I mark {string} won in the {crm} console") do |name, label|
  connection = crm_connection(label)
  visit integration_simulator_console_records_path(connection, record_type: crm_spec(label)[:deal])
  find("#crm_sim_deal option", text: name).select_option
  click_button "crm_sim_mark_won"
end

When("the {crm} client describes {string}") do |label, object|
  connection = crm_connection(label)
  @described = connection.connector.describe_object(connection, object)
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("{crm} holds a commitment record for {string} with CapHive's current figures") do |label, name|
  spec = crm_spec(label)
  commitment = CapitalCommitment.find(@paid_commitment_id)
  expect(commitment.investor.investor_name).to eq(name)
  record = crm_records(label, spec[:object]).find { |r| r.fields[spec[:id_field]] == "CH-#{commitment.id}" }
  expect(record).to be_present
  expect(BigDecimal(record.fields[spec[:paid]])).to eq((commitment.collected_amount_cents.to_d / 100).round(2))
  expect(BigDecimal(record.fields[spec[:unfunded]])).to eq(((commitment.committed_amount_cents - commitment.call_amount_cents).to_d / 100).round(2))
  @crm_record = record
end

Then("that record is linked to {string}'s {crm} account") do |name, label|
  expect(@crm_record.fields[crm_spec(label)[:account_link]]).to eq(crm_account(label, name).external_id)
end

Then("every {crm} commitment record links to its commitment on {string}") do |label, sub_domain|
  spec = crm_spec(label)
  records = crm_records(label, spec[:object]).to_a
  expect(records.size).to eq(20)
  records.each do |record|
    id = record.fields[spec[:id_field]].delete_prefix("CH-")
    expect(record.fields[spec[:url]]).to end_with("/capital_commitments/#{id}")
    expect(record.fields[spec[:url]]).to include("#{sub_domain}.") if ENV["BASE_DOMAIN"].present?
    expect(record.fields[spec[:account_link]]).to be_present
  end
end

Then("the newest {crm} delivery is {string} with {int} sent") do |label, result, sent|
  run = crm_deliveries(label).last
  expect([run.display_status, run.written_count]).to eq([result, sent])
end

Then("the newest {crm} delivery is {string} with {int} sent and {int} skipped") do |label, result, sent, skipped|
  run = crm_deliveries(label).last
  expect([run.display_status, run.written_count, run.skipped_count]).to eq([result, sent, skipped])
end

Then("the newest {crm} delivery is {string} with {int} sent and detail {string}") do |label, result, sent, detail|
  run = crm_deliveries(label).last
  expect([run.display_status, run.written_count, run.error_message]).to eq([result, sent, detail])
end

Then("the newest {crm} delivery is {string} after {int} attempts") do |label, result, attempts|
  run = crm_deliveries(label).last
  expect([run.display_status, run.attempts]).to eq([result, attempts])
end

Then("the newest {crm} delivery is {string} with detail {string}") do |label, result, detail|
  run = crm_deliveries(label).last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end

Then("{crm} received {int} figures request(s)") do |label, count|
  expect(crm_calls(label).where("url LIKE ?", crm_spec(label)[:figures_url]).count).to eq(count)
end

Then("{crm} received {int} deal queries") do |label, count|
  expect(crm_calls(label).where("url LIKE ?", crm_spec(label)[:deal_query_url]).count).to eq(count)
end

Then("{crm}'s token endpoint was called {int} time(s)") do |label, count|
  expect(crm_calls(label).where("url LIKE ?", crm_spec(label)[:token_url]).count).to eq(count)
end

Then("the {crm} review list holds {string} for {string} with amount {int}, close date {string} and owner {string}") do |label, name, account, amount, close, owner|
  item = crm_review_item(label, name)
  expect(item).to be_present
  expect(item.status).to eq("pending")
  expect(item.fields.values_at("account_name", "close_date", "owner")).to eq([account, close, owner])
  expect(item.fields["amount"].to_d).to eq(amount)
  expect(item.fields["account_id"]).to eq(crm_account(label, account).external_id)
end

Then("the {crm} review list holds {string}") do |label, name|
  expect(crm_review_item(label, name)&.status).to eq("pending")
end

Then("the {crm} review list is empty") do |label|
  expect(crm_connection(label).integration_review_items).to be_none
end

Then("the newest {crm} pass is {string} with read {int}") do |label, result, read|
  run = crm_passes(label).last
  expect([run.display_status, run.read_count]).to eq([result, read])
end

Then("the newest {crm} pass is {string} with detail {string}") do |label, result, detail|
  run = crm_passes(label).last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end

Then("the {crm} connection is {string} with {int} alert to Meera") do |label, status, count|
  connection = crm_connection(label)
  expect(connection.status).to eq(status)
  expect(alerts_for(connection, status).sum { |event| event.notifications.where(recipient: @user).count }).to eq(count)
end

Then("the {crm} connection is {string}") do |label, status|
  expect(crm_connection(label).status).to eq(status)
end

Then("{int} showcase LPs are matched on the {crm} connection") do |count, label|
  links = IntegrationMatcher.links(crm_connection(label))
  expect(links.where(local_id: Investor.where(entity_id: integration_entity.id).where("investor_name LIKE 'Showcase LP%'").select(:id)).count).to eq(count)
end

Then("{int} showcase LPs are suggested by {string} and {int} by {string}") do |count, by, other, other_by|
  ids = Investor.where(entity_id: integration_entity.id).where("investor_name LIKE 'Showcase LP%'").pluck(:id)
  tally = ids.filter_map { |id| page.all("#suggestion_by_#{id}").first&.text&.strip }.tally
  expect([tally.fetch(by, 0), tally.fetch(other_by, 0)]).to eq([count, other])
end

Then("the {crm} mapping isn't saved and the answer says {string}") do |label, text|
  expect(@mapping_status).to eq(422)
  expect(CGI.unescapeHTML(@mapping_body)).to include(text)
  expect(IntegrationFieldMapping.where(integration_connection_id: crm_connection(label).id)).to be_none
end

Then("the Fields tab says {string}") do |text|
  expect(page).to have_css("#integration_fields_message, #integration_fields_status, #integration_inbound_status", text:)
end

Then("the Fields tab shows {string} with the won rule {string}") do |object, rule|
  expect(page).to have_css("#integration_fields_status", text: object)
  expect(page).to have_css("#integration_inbound_status", text: rule)
end

Then("the described {crm} field {string} is an external id of type {string}") do |_label, name, type|
  field = Array(@described["fields"]).find { |f| f["name"] == name } || raise("no field #{name}")
  expect([field["externalId"], field["type"]]).to eq([true, type])
end

Then("the described {crm} field {string} has type {string}") do |_label, name, type|
  field = Array(@described["fields"]).find { |f| f["name"] == name } || raise("no field #{name}")
  expect(field["type"]).to eq(type)
end

Then("the described {crm} field {string} is a lookup to {string}") do |_label, name, object|
  field = Array(@described["fields"]).find { |f| f["name"] == name } || raise("no field #{name}")
  expect([field["type"], field["referenceTo"]]).to eq(["reference", [object]])
end

Then("the {crm} connection {string} is connected with a {word} per investor") do |label, name, _word|
  connection = IntegrationConnection.find_by!(entity_id: integration_entity.id, name:)
  expect(connection.status).to eq("connected")
  @crm_connections ||= {}
  @crm_connections[label] = connection
  names = crm_records(label, crm_spec(label)[:account]).map { |r| r.fields[crm_spec(label)[:account_name]] }
  expect(names).to include(*integration_entity.investors.pluck(:investor_name))
end

# ── Simulated consent (H13) ───────────────────────────────────────────────────────────────────────

When("I try a simulated {crm} connection and allow it") do |label|
  visit integration_connections_path
  click_button "integration_simulate_#{crm_spec(label)[:key]}"
  click_button "simulated_consent_allow"
end

# ── Isolation (X13, X14) ──────────────────────────────────────────────────────────────────────────

When(/^(an admin of another firm|an employee of my firm) posts Suggest, Send all figures and a field mapping to my (HubSpot|Dynamics 365) connection$/) do |who, label|
  session = who.start_with?("an admin") ? crm_other_session(:company_admin, other_firm: true) : crm_other_session(:employee)
  connection = crm_connection(label)
  spec = crm_spec(label)
  @runs_before = connection.integration_sync_runs.count
  @crm_statuses = [
    crm_post(session, :post, suggest_integration_connection_matches_path(connection)).first,
    crm_post(session, :post, send_all_integration_connection_path(connection)).first,
    crm_post(session, :post, save_integration_connection_field_mappings_path(connection), mapping_params(spec[:object], spec[:id_field], [["paid", spec[:paid]]])).first
  ]
end

Then("every one of those requests is refused") do
  expect(@crm_statuses - [302, 403, 404]).to be_empty
end

Then("nothing changed on the {crm} connection") do |label|
  connection = crm_connection(label)
  expect(connection.integration_sync_runs.count).to eq(@runs_before)
  expect(IntegrationFieldMapping.where(integration_connection_id: connection.id)).to be_none
  expect(IntegrationMatcher.links(connection)).to be_none
end

# ── HubSpot sign-in against its real hosts (stubbed) — H2, X16 ────────────────────────────────────

module HubspotSignInSteps
  def stub_hubspot_grant(portal)
    stub_request(:post, "https://api.hubapi.com/oauth/v1/token").to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { access_token: "CNportal#{portal}", refresh_token: "na1-refresh-#{portal}", expires_in: 1800, token_type: "bearer" }.to_json
    )
    stub_request(:get, %r{\Ahttps://api\.hubapi\.com/oauth/v1/access-tokens/}).to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { hub_id: portal, hub_domain: "alpha.hubspot.com", scopes: HubspotProvider::SCOPES.split, token_type: "access" }.to_json
    )
  end

  def hubspot_sign_in(path)
    rack_browser.post path
    location = rack_browser.last_response.headers["Location"].to_s
    expect(location).to start_with("https://app.hubspot.com/oauth/authorize")
    state = Rack::Utils.parse_query(URI(location).query.to_s)["state"]
    visit "/integrations/oauth/hubspot/callback?#{URI.encode_www_form(code: 'hs-code', state:)}"
  end
end
World(HubspotSignInSteps)

When("I connect HubSpot and HubSpot grants portal {int}") do |portal|
  stub_hubspot_grant(portal)
  hubspot_sign_in("/integrations/hubspot/connect")
end

Given("my entity has a HubSpot connection to portal {int} that needs reconnecting") do |portal|
  stub_hubspot_grant(portal)
  hubspot_sign_in("/integrations/hubspot/connect")
  @crm_connections ||= {}
  @crm_connections["HubSpot"] = IntegrationConnection.find_by!(entity_id: integration_entity.id, external_account_id: portal.to_s, provider: "hubspot")
  @crm_connections["HubSpot"].mark_needs_reconnect!("refused")
  @hubspot_credentials_before = @crm_connections["HubSpot"].reload.credentials
end

When("I reconnect it signing in to portal {int}") do |portal|
  WebMock.reset!
  stub_hubspot_grant(portal)
  hubspot_sign_in("/integrations/hubspot/connect?connection_id=#{crm_connection('HubSpot').id}")
end

Then("the HubSpot connection keeps its grant") do
  connection = crm_connection("HubSpot")
  expect([connection.credentials, connection.status]).to eq([@hubspot_credentials_before, "needs_reconnect"])
end

Then("the API log shows HubSpot's token lookup without the token") do
  call = IntegrationSimulatedApiCall.where(entity_id: integration_entity.id).where("url LIKE ?", "%/oauth/v1/access-tokens/%").last
  expect(call.url).to end_with("/oauth/v1/access-tokens/***")
  token = crm_connection("HubSpot").credentials_hash["access_token"]
  expect(IntegrationSimulatedApiCall.where(entity_id: integration_entity.id).where("url LIKE ? OR response_body LIKE ?", "%#{token}%", "%#{token}%")).to be_none
end

# ── Dynamics 365 sign-in against Microsoft's real hosts (stubbed) — H8, X7 ───────────────────────

module DynamicsSignInSteps
  TOKEN_URL = "https://login.microsoftonline.com/organizations/oauth2/v2.0/token"

  def stub_dynamics_grant(org)
    stub_request(:post, TOKEN_URL).to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { token_type: "Bearer", scope: "#{org}/user_impersonation", expires_in: 3599, access_token: "eyJ.beta", refresh_token: "0.AS.beta" }.to_json
    )
    stub_request(:get, "#{org}/api/data/v9.2/WhoAmI").to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { BusinessUnitId: SecureRandom.uuid, UserId: SecureRandom.uuid, OrganizationId: "0b0e0b0e-0000-4000-8000-000000000001" }.to_json
    )
  end

  def start_dynamics_sign_in(org_url)
    rack_browser.post "/integrations/dynamics/connect", { org_url: }
    @dynamics_start = rack_browser.last_response
    @dynamics_start.headers["Location"].to_s
  end
end
World(DynamicsSignInSteps)

When("I connect Dynamics 365 with the org URL {string}") do |org|
  stub_dynamics_grant(org)
  location = start_dynamics_sign_in(org)
  expect(location).to start_with("https://login.microsoftonline.com/organizations/oauth2/v2.0/authorize")
  query = Rack::Utils.parse_query(URI(location).query.to_s)
  @dynamics_scope = query["scope"]
  visit "/integrations/oauth/dynamics/callback?#{URI.encode_www_form(code: 'dy-code', state: query['state'])}"
end

Then("the sign-in asked Microsoft for a token for {string} only") do |org|
  expect(@dynamics_scope).to eq("#{org}/.default offline_access")
  expect(a_request(:post, DynamicsSignInSteps::TOKEN_URL).with { |req| Rack::Utils.parse_query(req.body)["scope"] == "#{org}/.default offline_access" })
    .to have_been_made.once
end

When("I try to connect Dynamics 365 with the org URL {string}") do |org|
  @dynamics_location = start_dynamics_sign_in(org)
end

Then("I am not sent to Microsoft and I am told {string}") do |text|
  expect(URI(@dynamics_location).host).not_to eq("login.microsoftonline.com")
  expect(URI(@dynamics_location).path).to eq("/integration_connections").or eq("/integrations")
  visit @dynamics_location
  expect(page).to have_text(text)
  expect(a_request(:any, /microsoftonline|dynamics\.com/)).not_to have_been_made
end

Given("the Dynamics 365 refresh token is noted") do
  @dynamics_refresh_before = crm_connection("Dynamics 365").credentials_hash["refresh_token"]
end

Then("the new Dynamics 365 refresh token is stored") do
  now = crm_connection("Dynamics 365").credentials_hash["refresh_token"]
  expect(now).to be_present
  expect(now).not_to eq(@dynamics_refresh_before)
end

# ── Shared CRM layer (§ 1) ───────────────────────────────────────────────────────────────────────

Then("the systems {string} are not set up in this region, with a simulated connection offered") do |keys|
  keys.split(",").map(&:strip).each do |key|
    within("#integration_catalogue_#{key}") do
      expect(page).to have_text("Not set up in this region")
      expect(page).to have_button("Try a simulated connection")
      expect(page).to have_no_text("Coming soon")
    end
  end
end

Then("the Fields tabs show:") do |table|
  table.raw.each do |label, object, rule|
    connection = label == "Salesforce" ? sf_connection : crm_connection(label)
    visit integration_connection_field_mappings_path(connection)
    expect(page).to have_css("#integration_fields_status", text: object)
    expect(page).to have_css("#integration_inbound_status", text: rule)
  end
end

# ── Showcase (§ 5) ───────────────────────────────────────────────────────────────────────────────

Given("the showcase was prepared before HubSpot and Dynamics 365") do
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  IntegrationShowcase::CRM_KEYS.each { |key| showcase.crm_connection(key)&.update_columns(status: "disconnected") }
  @salesforce_before = showcase.data["salesforce_connection_id"]
  showcase.update!(data: showcase.data.except(*IntegrationShowcase::CRM_KEYS.map { |key| "#{key}_connection_id" }))
end

Then("Alpha's showcase has simulated HubSpot and Dynamics 365 connections and kept its Salesforce connection") do
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  expect(showcase).to be_complete
  expect(IntegrationShowcase::CRM_KEYS.map { |key| [showcase.crm_connection(key)&.status, showcase.crm_connection(key)&.simulated?] })
    .to eq([["connected", true], ["connected", true]])
  expect(showcase.data["salesforce_connection_id"]).to eq(@salesforce_before)
end

# ── Simulators (§ 4) ─────────────────────────────────────────────────────────────────────────────

When("the simulated Dynamics 365 is asked for opportunities with the filter {string}") do |filter|
  connection = crm_connection("Dynamics 365")
  http = connection.connector.http_for(connection)
  @odata_response = http.get("#{DynamicsMockApi::ORG_URL}/api/data/v9.2/opportunities", { "$select" => "name", "$filter" => filter },
                             "Authorization" => "Bearer #{connection.credentials_hash['access_token']}")
end

Then("it answers {int} with Dataverse's error {string}") do |status, message|
  body = JSON.parse(@odata_response.body)
  expect([@odata_response.status, body.dig("error", "message")]).to eq([status, message])
  expect(body.dig("error", "code")).to match(/\A0x[0-9a-f]{8}\z/)
end

When("a request with an unknown token reaches the simulated HubSpot and the simulated Dynamics 365") do
  hubspot = crm_connection("HubSpot")
  dynamics = crm_connection("Dynamics 365")
  @unknown_token_statuses = [
    hubspot.connector.http_for(hubspot).post("https://api.hubapi.com/crm/v3/objects/companies/search", "{}", "Authorization" => "Bearer nope").status,
    dynamics.connector.http_for(dynamics).get("#{DynamicsMockApi::ORG_URL}/api/data/v9.2/accounts", { "$select" => "name" }, "Authorization" => "Bearer nope").status
  ]
end

Then("both answer 401 and no request left CapHive for either CRM") do
  expect(@unknown_token_statuses).to eq([401, 401])
  expect(a_request(:any, /hubapi\.com|hubspot\.com|dynamics\.com|microsoftonline\.com/)).not_to have_been_made
end
