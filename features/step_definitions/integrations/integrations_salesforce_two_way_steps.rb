# frozen_string_literal: true

# Salesforce two-way sync (openspec/changes/salesforce-two-way-sync/business-rules.md). Reused:
# integrations_salesforce_steps.rb (sf_connection, sf_records, match_investors, "all figures were sent", passes,
# deliveries), integrations_events_steps.rb (alerts), integrations_steps.rb ("I am not a company admin").

module IntegrationsSalesforceTwoWaySteps
  def sf_commitment_record(name)
    investor = Investor.find_by!(entity_id: integration_entity.id, investor_name: name)
    ids = CapitalCommitment.where(investor_id: investor.id).pluck(:id).map { |id| "CH-#{id}" }
    sf_records("CapHive_Commitment__c").find { |r| ids.include?(r.fields["CapHive_Id__c"]) } || raise("no Salesforce record for #{name}")
  end

  def sf_account_link(name)
    investor = Investor.find_by!(entity_id: integration_entity.id, investor_name: name)
    IntegrationMatcher.links(sf_connection).find_by(local_id: investor.id)
  end
end
World(IntegrationsSalesforceTwoWaySteps)

Given("{string}'s Salesforce record has {string} edited to {string}") do |name, field, value|
  record = sf_commitment_record(name)
  record.update!(fields: record.fields.merge(field => value.match?(/\A-?\d+(\.\d+)?\z/) ? value.to_d.to_f : value))
end

Given("{string}'s Salesforce record has {string} stored as text") do |name, field|
  record = sf_commitment_record(name)
  record.update!(fields: record.fields.merge(field => format("%.1f", record.fields[field].to_d)))
end

Given("{string}'s Salesforce record is deleted in Salesforce") do |name|
  sf_commitment_record(name).update!(deleted_at: Time.current)
end

Given("{string}'s Salesforce Account is deleted in Salesforce") do |name|
  sf_connection.integration_simulated_records.live.find_by!(external_id: sf_account_link(name).external_id).update!(deleted_at: Time.current)
end

Given("Put right edits is off for the Salesforce connection") do
  sf_connection.update!(settings: sf_connection.settings_hash.merge("correct_edits" => false))
end

When("a Salesforce sync runs") do
  @connection = sf_connection
  @sf_mark = sf_calls.maximum(:id).to_i
  IntegrationPassJob.perform_now(sf_connection.id, "manual", @user.id)
end

When("I resend all figures on the Salesforce connection") do
  visit integration_connection_path(sf_connection)
  click_button "confirm_resend_#{sf_connection.id}"
end

When("I switch Put right edits off directly") do
  page.driver.submit :patch, correct_edits_integration_connection_path(sf_connection), correct_edits: "0"
end

Then("{string}'s Salesforce record has {string} as in CapHive") do |name, field|
  record = sf_commitment_record(name)
  investor = Investor.find_by!(entity_id: integration_entity.id, investor_name: name)
  rows, = SalesforceCommitmentRows.for(sf_connection, CapitalCommitment.where(investor_id: investor.id))
  expect(record.fields[field].to_d).to eq(rows.first.fields[field].to_d)
end

Then("{string}'s Salesforce record has {string} still {string}") do |name, field, value|
  expect(sf_commitment_record(name).fields[field].to_d).to eq(value.to_d)
end

Then("{string} is not matched to a Salesforce Account") do |name|
  expect(sf_account_link(name)).to be_nil
end

Then("the newest Salesforce pass is {string} with detail containing {string}") do |result, text|
  run = sf_passes.last
  expect(run.display_status).to eq(result)
  expect(run.error_message.to_s).to include(text)
end

Then("the newest Salesforce pass has no detail") do
  expect(sf_passes.last.error_message).to be_blank
end

Then("the sync made no upsert request") do
  expect(sf_calls.where(id: (@sf_mark + 1)..).where(http_method: "PATCH")).to be_none
  expect(sf_calls.where(id: (@sf_mark + 1)..).where("url LIKE ?", "%composite%")).to be_none
end

Then("Put right edits is still on for the Salesforce connection") do
  expect(sf_connection.settings_hash["correct_edits"]).not_to eq(false)
end
