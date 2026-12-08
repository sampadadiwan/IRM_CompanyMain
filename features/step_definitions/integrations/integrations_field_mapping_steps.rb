# frozen_string_literal: true

# Field mapping (openspec/changes/integration-field-mapping/business-rules.md). Reused:
# integrations_salesforce_steps.rb (sf_connection, sf_records, matching and send steps).

# Today's 11 fields on CapHive's commitment object, as sent before field mapping existed
TODAYS_COMMITMENT_FIELDS = %w[CapHive_Id__c Account__c Fund__c Folio__c Currency__c Committed__c Called__c Paid__c Unfunded__c
                              Distributed__c CapHive_URL__c].freeze

Then("the simulated Salesforce has {int} {string} records with today's {int} fields") do |count, object, fields|
  records = sf_records(object).to_a
  expect(records.size).to eq(count)
  expect(TODAYS_COMMITMENT_FIELDS.size).to eq(fields)
  records.each { |r| expect(r.fields.keys).to match_array(TODAYS_COMMITMENT_FIELDS) }
end

# E1 — the links a send before this change left behind: fingerprints of the hash the old code built,
# written out here by hand (not through the new code) so the test proves the two agree
Given("all figures were sent the way they were before field mapping existed") do
  connection = sf_connection
  accounts = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "Investor", external_type: "Account")
                                  .pluck(:local_id, :external_id).to_h
  now = Time.current
  CapitalCommitment.where(entity_id: connection.entity_id, investor_id: accounts.keys).includes(:fund).find_each do |cc|
    major = ->(cents) { (cents.to_d / 100).round(2).to_f }
    fields = { "CapHive_Id__c" => "CH-#{cc.id}", "Account__c" => accounts[cc.investor_id], "Fund__c" => cc.fund.name, "Folio__c" => cc.folio_id.to_s,
               "Currency__c" => cc.fund.currency, "Committed__c" => major.call(cc.committed_amount_cents), "Called__c" => major.call(cc.call_amount_cents),
               "Paid__c" => major.call(cc.collected_amount_cents),
               "Unfunded__c" => major.call(cc.committed_amount_cents.to_d - cc.call_amount_cents.to_d),
               "Distributed__c" => major.call(cc.distribution_amount_cents),
               "CapHive_URL__c" => IntegrationEventPayload.url(connection.entity, :capital_commitment_path, cc.id) }
    IntegrationRecordLink.create!(entity_id: connection.entity_id, integration_connection: connection, local: cc, external_type: "CapHive_Commitment__c",
                                  external_id: "CH-#{cc.id}", origin: "caphive", fingerprint: IntegrationRecordLink.fingerprint(fields), last_synced_at: now)
  end
end

When("the Salesforce client describes {string}") do |object|
  provider = sf_connection.connector
  client = SalesforceClient.new(http: provider.http_for(sf_connection), session: IntegrationOauthSession.new(sf_connection, provider))
  @described = client.describe(object)
end

def described_field(name) = Array(@described["fields"]).find { |f| f["name"] == name } || raise("no field #{name}")

Then("the described field {string} is an external id") do |name|
  expect(described_field(name)["externalId"]).to be(true)
end

Then("the described field {string} is a lookup to {string}") do |name, object|
  expect([described_field(name)["type"], described_field(name)["referenceTo"]]).to eq(["reference", [object]])
end

Then("the described field {string} has type {string}") do |name, type|
  expect(described_field(name)["type"]).to eq(type)
end

# ── Outbound (§ 2) ───────────────────────────────────────────────────────────────────────────────

module FieldMappingSteps
  def outbound_key(label) = IntegrationFieldCatalogue::OUTBOUND.find { |f| f.label == label }&.key || raise("no figure #{label}")

  def mapping_params(object, external_id, rows)
    { object:, external_id_field: external_id,
      rows: rows.each_with_index.to_h { |(key, field, value), i| [i.to_s, { key:, external_field: field, fixed_value: value.to_s }] } }
  end

  def standard_rows = [%w[account LP_Account__c], %w[committed LP_Commitment__c], %w[paid LP_Paid__c], %w[fund Fund_Name__c]]

  # An integration session (another user) or the signed-in rack-test browser
  def post_mapping(session, form)
    path = save_integration_connection_field_mappings_path(sf_connection)
    if session.is_a?(ActionDispatch::Integration::Session)
      session.post path, params: form
      @mapping_status = session.response.status
      @mapping_body = session.response.body
    else
      session.post path, form
      @mapping_status = session.last_response.status
      @mapping_body = session.last_response.body
    end
  end

  def describe_calls = sf_connection.integration_simulated_api_calls.where("url LIKE ?", "%/describe%")
end
World(FieldMappingSteps)

When("I map the figures on the Fields tab to {string} with CapHive's id in {string}:") do |object, external_id, table|
  visit integration_connection_field_mappings_path(sf_connection)
  fill_in "integration_fields_object", with: object
  click_button "integration_fields_load"
  find("#integration_fields_external_id").find("option[value='#{external_id}']").select_option
  table.raw.each do |label, field|
    find("#integration_field_#{outbound_key(label)}").find("option[value='#{field}']").select_option
  end
  click_button "integration_fields_save"
end

Given("the figures are mapped to {string} with {string} fixed in {string}") do |object, value, field|
  rows = (standard_rows + [["fixed_1", field, value]]).map { |key, f, v| { "key" => key, "external_field" => f, "fixed_value" => v.to_s } }
  settings = { "outbound_object" => object, "external_id_field" => "CapHive_Id__c" }
  result = IntegrationFieldMappingCheck.call(sf_connection, :outbound, object, rows, settings)
  expect(result.errors).to eq([])
  IntegrationFieldMapping.save!(sf_connection, :outbound, rows, settings)
end

Then("the simulated Salesforce has {int} {string} records with fields {string}") do |count, object, names|
  records = sf_records(object).to_a
  expect(records.size).to eq(count)
  records.each { |r| expect(r.fields.keys).to match_array(names.split(",").map(&:strip)) }
end

Then("the simulated Salesforce has {int} {string} records") do |count, object|
  expect(sf_records(object).count).to eq(count)
end

Then("the simulated Salesforce has no {string} records") do |object|
  expect(sf_records(object)).to be_none
end

Then("every {string} record has {string} {string}") do |object, field, value|
  values = sf_records(object).map { |r| r.fields[field] }
  expect(values.size).to eq(20)
  expect(values.uniq).to eq([value])
end

Then("no {string} record carries a Called value") do |object|
  expect(sf_records(object).flat_map { |r| r.fields.keys }.grep(/call/i)).to be_empty
end

Then("the {int} {string} records are unchanged") do |count, object|
  records = sf_records(object).to_a
  expect(records.size).to eq(count)
  expect(records.map { |r| r.fields.keys.sort }.uniq).to eq([TODAYS_COMMITMENT_FIELDS.sort])
end

When("I save a mapping to {string} with {string} in {string}") do |object, label, field|
  rows = standard_rows.reject { |key, _| key == outbound_key(label) } + [[outbound_key(label), field]]
  @describe_calls_before = describe_calls.count
  post_mapping(rack_browser, mapping_params(object, "CapHive_Id__c", rows))
end

When("I save a mapping to {string} with CapHive's id in {string}") do |object, external_id|
  post_mapping(rack_browser, mapping_params(object, external_id, standard_rows))
end

Then("the mapping isn't saved and the answer says {string}") do |text|
  expect(@mapping_status).to eq(422)
  expect(CGI.unescapeHTML(@mapping_body)).to include(text)
  expect(IntegrationFieldMapping.where(integration_connection_id: sf_connection.id)).to be_none
end

When("I load the fields of {string} on the Fields tab") do |object|
  visit integration_connection_field_mappings_path(sf_connection)
  fill_in "integration_fields_object", with: object
  click_button "integration_fields_load"
end

Then("Salesforce was not asked to describe anything") do
  expect(describe_calls.count).to eq(@describe_calls_before)
end

When("an employee of my firm posts a field mapping directly") do
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  post_mapping(session, mapping_params("Fund_Commitment__c", "CapHive_Id__c", standard_rows))
end

When("an admin of another firm posts a field mapping to my connection") do
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  set_entity_flag(other, :enable_integrations)
  admin = FactoryBot.create(:user, entity: other)
  admin.add_role :company_admin
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, admin)
  post_mapping(session, mapping_params("Fund_Commitment__c", "CapHive_Id__c", standard_rows))
end

# The app answers a record outside the user's scope with its not-found redirect (or 403/404), never success
Then("the field mapping request is refused") do
  expect([302, 403, 404]).to include(@mapping_status)
end

Then("the connection still uses CapHive's default fields") do
  expect(IntegrationFieldMapping.where(integration_connection_id: sf_connection.id)).to be_none
  expect(IntegrationFieldMapping.effective(sf_connection, :outbound).object).to eq("CapHive_Commitment__c")
end

# ── Match keys (§ 3) ─────────────────────────────────────────────────────────────────────────────

module MatchKeySteps
  def lp_name(n) = format("Showcase LP %02d", n)
  def lp_account(name) = sf_records("Account").find { |r| r.fields["Name"] == name } || raise("no Account #{name}")
  def lp_tax_id(name) = InvestorKyc.where(investor: Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: name), verified: true).last&.PAN

  def set_account_field(record, field, value)
    record.update!(fields: record.fields.merge(field => value))
  end

  def suggestions_by
    page.all("[id^='suggestion_by_']").map { |el| el.text.strip }.tally
  end
end
World(MatchKeySteps)

Given(/^showcase LPs (\d+) to (\d+) have their tax id in their Account's "([^"]*)"$/) do |from, to, field|
  (from.to_i..to.to_i).each { |n| set_account_field(lp_account(lp_name(n)), field, lp_tax_id(lp_name(n))) }
end

Given(/^showcase LPs (\d+) to (\d+) have their CapHive id in their Account's "([^"]*)"$/) do |from, to, field|
  (from.to_i..to.to_i).each do |n|
    set_account_field(lp_account(lp_name(n)), field, Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: lp_name(n)).id.to_s)
  end
end

Given(/^showcase LPs (\d+) to (\d+) have a Contact with their email on their Account$/) do |from, to|
  (from.to_i..to.to_i).each do |n|
    investor = Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: lp_name(n))
    IntegrationSimulatedRecord.write!(sf_connection, "Contact", { "LastName" => "Ops", "Email" => investor.primary_email,
                                                                  "AccountId" => lp_account(lp_name(n)).external_id }, origin: "console")
  end
end

Given(/^the match keys are (.+)$/) do |text|
  keys = text.split(/,\s*then\s*/).map do |part|
    case part
    when /\Atax id in "([^"]+)"\z/ then { "key" => "tax_id", "field" => Regexp.last_match(1) }
    when /\Aexternal id in "([^"]+)"\z/ then { "key" => "external_id", "field" => Regexp.last_match(1) }
    when "email" then { "key" => "email" }
    when "name", "exact name" then { "key" => "name" }
    else raise "unknown key #{part}"
    end
  end
  IntegrationFieldMapping.save_settings!(sf_connection, "match_keys" => keys)
end

Given("{string} has no verified KYC") do |name|
  InvestorKyc.where(investor: Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: name)).update_all(verified: false)
end

Given("the Account of {string} also carries the tax id of {string}") do |holder, owner|
  set_account_field(lp_account(holder), "PAN__c", lp_tax_id(owner))
end

Given("an investor {string} with the verified tax id {string}") do |name, tax_id|
  investor = make_investor(integration_entity, name)
  kyc = InvestorKyc.new(entity: integration_entity, investor:, full_name: name, kyc_type: "non_individual", residency: "foreign", PAN: tax_id,
                        address: "1 Main St", corr_address: "1 Main St", bank_name: "Bank", bank_branch: "NY", bank_account_type: "Current",
                        bank_account_number: "123456789", ifsc_code: "BANK0000001", birth_date: Date.new(1980, 1, 1), verified: true,
                        submission_status: "verified")
  kyc.skip_cf_before_save = true if kyc.respond_to?(:skip_cf_before_save=)
  kyc.save!
end

Given("a Salesforce Account {string} with {string} {string}") do |name, field, value|
  IntegrationSimulatedRecord.write!(sf_connection, "Account", { "Name" => name, "Type" => "Investor", field => value }, origin: "console")
end

Then("I see {int} suggestions by {string} and {int} by {string}") do |count, by, other, other_by|
  tally = suggestions_by
  expect([tally.fetch(by, 0), tally.fetch(other_by, 0)]).to eq([count, other])
end

Then("{string} is suggested by {string}") do |name, by|
  investor = Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: name)
  expect(find("#suggestion_by_#{investor.id}").text.strip).to eq(by)
end

Then("{string} is suggested by {string} with the Account {string}") do |name, by, account|
  investor = Investor.find_by!(entity_id: sf_connection.entity_id, investor_name: name)
  row = find("#suggestion_by_#{investor.id}").find(:xpath, "ancestor::tr")
  expect([find("#suggestion_by_#{investor.id}").text.strip, row.text.include?(account)]).to eq([by, true])
end

Then("no LP's tax id appears in the Salesforce API log") do
  taxes = (1..20).filter_map { |n| lp_tax_id(lp_name(n)) }
  logged = sf_connection.integration_simulated_api_calls.pluck(:url, :response_body).flatten.compact.join(" ")
  expect(taxes.select { |t| logged.include?(t) }).to eq([])
  expect(logged).to include("[masked]")
end

When("I save the match keys tax id in {string} on the Fields tab") do |field|
  visit integration_connection_field_mappings_path(sf_connection)
  find("#integration_match_key_0").find("option[value='tax_id']").select_option
  fill_in "integration_match_key_field_0", with: field
  click_button "integration_match_keys_save"
end

Then("the connection still matches by exact name") do
  expect(IntegrationFieldMapping.effective(sf_connection.reload, :outbound).match_keys).to eq([{ "key" => "name" }])
end

# Simulated E10 — the lookups Suggest makes, one long (150 names) and one by tax id
When("the Salesforce client looks up {int} names and the tax id {string}") do |count, tax_id|
  provider = sf_connection.connector
  @calls_before = sf_connection.integration_simulated_api_calls.count
  provider.accounts_by(sf_connection.reload, "name", "Name", Array.new(count) { |i| "Long Investor Name Number #{i}" })
  provider.accounts_by(sf_connection, "tax_id", "PAN__c", [tax_id])
end

Then("the Salesforce API log has those calls with {string} masked") do |tax_id|
  calls = sf_connection.integration_simulated_api_calls.order(:id).offset(@calls_before).to_a
  expect(calls.size).to eq(3) # 150 names = 2 queries of ≤ 100, then the tax id
  expect(calls.map { |c| c.url.length }.max).to be <= 2048
  expect(calls.map { |c| CGI.unescape(c.url) }.join).not_to include(tax_id)
  expect(CGI.unescape(calls.last.url)).to include("PAN__c IN ([masked]")
end

# ── Inbound (§ 4) ────────────────────────────────────────────────────────────────────────────────

Given("a Salesforce opportunity {string} at stage {string} with {string} {int}") do |name, stage, field, amount|
  account = sf_records("Account").first
  IntegrationSimulatedRecord.write!(sf_connection, "Opportunity", { "Name" => name, "AccountId" => account.external_id, "Amount" => "1",
                                                                    "CloseDate" => "2026-12-01", "StageName" => stage,
                                                                    "IsWon" => (stage == "Closed Won").to_s, field => amount.to_s,
                                                                    "OwnerName" => "Anika Rao" }, origin: "console")
end

When("I set the won deals' amount to {string} on the Fields tab") do |field|
  visit integration_connection_field_mappings_path(sf_connection)
  fill_in "integration_inbound_amount", with: field
  click_button "integration_inbound_save"
end

When("I set the won deals to {string} = {string} on the Fields tab") do |field, value|
  visit integration_connection_field_mappings_path(sf_connection)
  fill_in "integration_won_field", with: field
  fill_in "integration_won_value", with: value
  fill_in "integration_inbound_amount", with: "Commitment_Amount__c"
  click_button "integration_inbound_save"
end

Then("the review item {string} has the amount {int}") do |name, amount|
  expect(review_item_named(name).fields["amount"].to_d).to eq(amount.to_d)
end

Then("the review list holds {string} and not {string}") do |held, not_held|
  expect(review_item_named(held)).to be_present
  expect(review_item_named(not_held)).to be_nil
end

Then("the won deals still use CapHive's defaults") do
  expect(IntegrationFieldMapping.where(integration_connection_id: sf_connection.id, direction: "inbound")).to be_none
end
