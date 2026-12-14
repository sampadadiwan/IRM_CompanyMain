# frozen_string_literal: true

# Scheduled fetch (openspec/changes/salesforce-connector/business-rules.md § 1). Reused:
# integrations_steps.rb (integration_entity, set_entity_flag, alerts_for), integrations_events_steps.rb
# ("the integrations sweep runs"), integrations_capture_steps.rb (make_investor).

module IntegrationsPassSteps
  def create_fetcher_connection(entity, status: "connected", name: "Test fetcher · alpha")
    IntegrationProviders.register_for_test!("test_fetcher", TestFetcherProvider)
    IntegrationConnection.create!(entity:, owner: entity, provider: "test_fetcher", name:, status:, credentials: "{}",
                                  connected_at: 10.days.ago, settings: {}, subscribed_events: [])
  end

  def passes = @connection.reload.integration_sync_runs.where(kind: "pass").order(:id)
  def newest_pass = passes.last
end
World(IntegrationsPassSteps)

Given("my entity has investors {string}") do |names|
  names.split(",").map(&:strip).each { |name| make_investor(integration_entity, name) }
end

Given("my entity has a Test fetcher connection") do
  @connection = create_fetcher_connection(integration_entity)
end

Given("the test fetcher returns {int} record(s)") do |count|
  names = ['Rhea Family Trust', 'Nadia Holdings']
  TestFetcherProvider.records = Array.new(count) do |i|
    investor = names[i % names.size]
    investor = "Fetched LP #{i}" if i >= names.size
    make_investor(integration_entity, investor) unless Investor.exists?(entity_id: integration_entity.id, investor_name: investor)
    { "id" => "C-#{i + 1}", "investor" => investor, "name" => investor }
  end
end

Given(/^the test fetcher returns "([^"]*)" for "([^"]*)" named "([^"]*)"$/) do |id, investor, name|
  TestFetcherProvider.records = [{ "id" => id, "investor" => investor, "name" => name }]
end

Given("the connection's last pass started {int} minutes ago") do |minutes|
  @connection.update_columns(last_pass_started_at: minutes.minutes.ago)
end

Given("Test fetcher connections that are {string}, {string} and {string}, all due") do |*statuses|
  @others = statuses.map do |status|
    create_fetcher_connection(integration_entity, status:, name: "Test fetcher · #{status}").tap do |c|
      c.update_columns(last_pass_started_at: 2.hours.ago)
    end
  end
  @connection.update_columns(last_pass_started_at: 1.minute.ago)
end

Then("none of them has a pass") do
  @others.each { |c| expect(c.integration_sync_runs.where(kind: "pass")).to be_none }
end

When(/^a pass (?:runs|ran)$/) do
  IntegrationPassJob.perform_now(@connection.id, "manual", @user.id)
end

Given("a pass is running") do
  @connection.claim_pass!
end

Given("a pass claimed the connection {int} minutes ago and never finished") do |minutes|
  @connection.update_columns(sync_started_at: minutes.minutes.ago)
end

When("I click Sync now on the connection") do
  visit integration_connection_path(@connection)
  click_button dom_id_for(@connection, :sync_now)
end

def dom_id_for(record, prefix) = "#{prefix}_#{record.model_name.param_key}_#{record.id}"

Given("{string} is a record CapHive created for {string}") do |id, investor|
  IntegrationRecordLink.link!(@connection, Investor.find_by!(investor_name: investor), external_type: "Contact", external_id: id,
                                                                                       origin: "caphive")
end

Given("the test fetcher fails once with a server error") do
  TestFetcherProvider.failures = [:transient]
end

Given("the test fetcher always fails with a server error") do
  TestFetcherProvider.fail_always = :transient
end

Given("the test fetcher refuses access") do
  TestFetcherProvider.failures = [:refused]
end

Then("the connection has no passes") do
  expect(passes).to be_none
end

Then("the connection has {int} pass {string} with read {int}, written {int}, skipped {int}, failed {int}") do |count, result, read, written, skipped, failed|
  expect(passes.count).to eq(count)
  run = newest_pass
  expect([run.display_status, run.read_count, run.written_count, run.skipped_count, run.failed_count]).to eq([result, read, written, skipped, failed])
end

Then("the connection has {int} pass {string} with detail {string}") do |count, result, detail|
  expect(passes.count).to eq(count)
  expect([newest_pass.display_status, newest_pass.error_message]).to eq([result, detail])
end

Then("the connection has {int} pass {string} after {int} attempts") do |count, result, attempts|
  expect(passes.count).to eq(count)
  expect([newest_pass.display_status, newest_pass.attempts]).to eq([result, attempts])
end

Then("the newest pass made {int} attempt(s)") do |attempts|
  expect(newest_pass.attempts).to eq(attempts)
end

Then("the newest pass counts written {int}") do |written|
  expect(newest_pass.written_count).to eq(written)
end

Then("the newest pass counts skipped {int} and written {int}") do |skipped, written|
  expect([newest_pass.skipped_count, newest_pass.written_count]).to eq([skipped, written])
end

Then("the newest pass counts failed {int} with detail {string}") do |failed, detail|
  expect([newest_pass.failed_count, newest_pass.error_message]).to eq([failed, detail])
end

Then("{string} is matched to {string} with origin {string}") do |id, investor, origin|
  link = IntegrationRecordLink.find_for_external(@connection, "Contact", id)
  expect(link.local).to eq(Investor.find_by!(entity_id: @connection.entity_id, investor_name: investor))
  expect(link.origin).to eq(origin)
end

Then("the fetcher connection is {string} with its first failure time set") do |status|
  expect(@connection.reload.status).to eq(status)
  expect(@connection.first_failed_at).to be_present
end

Then("the fetcher connection is {string} with {int} alert to Meera") do |status, count|
  expect(@connection.reload.status).to eq(status)
  alerts = alerts_for(@connection, status).sum { |event| event.notifications.where(recipient: @user).count }
  expect(alerts).to eq(count)
end

Given("{string} has a Test fetcher connection with {string} matched to its investor {string}") do |tenant, id, investor|
  entity = Entity.find_by!(name: tenant)
  set_entity_flag(entity, :enable_integrations)
  @beta_connection = create_fetcher_connection(entity, name: "Test fetcher · beta")
  @beta_link = IntegrationRecordLink.link!(@beta_connection, make_investor(entity, investor), external_type: "Contact", external_id: id,
                                                                                              origin: "external")
end

Then("Beta's match for {string} is unchanged") do |_id|
  expect(@beta_link.reload.local.investor_name).to eq("Orion Pension")
  expect(@beta_link.integration_connection_id).to eq(@beta_connection.id)
end

Given("the test fetcher raises an unexpected error") do
  TestFetcherProvider.failures = [:bug]
end

Then("the connection is not claimed") do
  expect(@connection.reload.sync_started_at).to be_nil
end

Given("a delivery entry has been Running with no progress for {int} hours") do |hours|
  @run = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "event_delivery",
                                    trigger: "event", event_name: "capital_call.approved", status: "running", attempts: 1,
                                    queued_at: hours.hours.ago, started_at: hours.hours.ago, payload: {})
  @run.update_columns(updated_at: hours.hours.ago)
end

Then("that entry is {string} with detail {string}") do |result, detail|
  expect([@run.reload.display_status, @run.error_message]).to eq([result, detail])
end
