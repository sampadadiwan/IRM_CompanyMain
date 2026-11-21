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
