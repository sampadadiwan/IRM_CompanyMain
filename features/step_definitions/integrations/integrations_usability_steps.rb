# frozen_string_literal: true

# Integration usability (openspec/changes/integration-usability/business-rules.md). Reused: webhook steps
# (endpoint, answers, requests), events steps (call, distribution, approvals), Xero steps, integrations steps.

Given("the endpoint answers {int} {int} times, then {int}") do |status, times, after|
  stub_webhook_endpoint(@webhook_url, *Array.new(times) { { status:, body: "" } }, { status: after, body: "" })
end

When("I open the Activity tab of the endpoint") do
  visit activity_integration_connection_path(@connection)
end

When("I click Retry on the newest failed entry") do
  run = @connection.integration_sync_runs.where(status: "failed").order(:id).last
  visit activity_integration_connection_path(@connection)
  click_button "integration_retry_#{run.id}"
end

When("I click Retry all failed") do
  visit activity_integration_connection_path(@connection)
  click_button "integration_retry_failed"
end

When("I filter Activity by {string}") do |label|
  visit activity_integration_connection_path(@connection)
  value = find("#integration_activity_result").find("option", text: label, exact_text: true).value
  visit activity_integration_connection_path(@connection, result: value)
end

When("I post a retry of the newest failed entry directly") do
  run = @connection.integration_sync_runs.where(status: "failed").order(:id).last
  @requests_before = webhook_requests.size
  page.driver.submit :post, retry_run_integration_connection_path(@connection, run_id: run.id), {}
end

Then("the newest entry is a {string} retry {string}") do |event, result|
  run = @connection.integration_sync_runs.order(:id).last
  expect([run.display_event, run.display_status, run.payload["retry_of"].present?]).to eq([event, result, true])
end

Then("the receiver saw the same delivery id twice") do
  ids = webhook_requests.map { |request| header_of(request, "X-CapHive-Delivery") }
  expect(ids.size).to eq(2)
  expect(ids.uniq.size).to eq(1)
end

Then("{string} has {int} delivered retries") do |name, count|
  expect(connection_named(name).integration_sync_runs.count { |r| r.payload.is_a?(Hash) && r.payload["retry_of"] && r.status == "succeeded" }).to eq(count)
end

Then("there is no Retry all failed button") do
  visit activity_integration_connection_path(@connection)
  expect(page).to have_no_css("#integration_retry_failed")
end

Then("Activity lists only {string} entries") do |result|
  expect(page).to have_css("#integration_activity tbody tr")
  expect(all("#integration_activity tbody tr").map { |row| row.all("td")[2].text }.uniq).to eq([result])
end

Then("the original failed entry has no Retry button") do
  original = @connection.integration_sync_runs.where(status: "failed").order(:id).first
  visit activity_integration_connection_path(@connection)
  expect(page).to have_no_css("#integration_retry_#{original.id}")
end

Then("the connection page shows a {string} card and no {string} card") do |shown, hidden|
  visit integration_connection_path(@connection)
  within("#integration_connection_stats") do
    expect(page).to have_text(shown)
    expect(page).to have_no_text(hidden)
  end
end

Then("the first connection on the Integrations page is {string} with {string}") do |name, error|
  visit integration_connections_path
  first_row = first("#integration_connections_table tbody tr")
  expect(first_row[:id]).to eq(ActionView::RecordIdentifier.dom_id(connection_named(name)))
  expect(first_row).to have_text(error)
end

Then("nothing more reached the endpoint") do
  expect(webhook_requests.size).to eq(@requests_before)
end

Then("the example message for {string} shows {string} and {string}") do |event, first, second|
  within("#integration_example_#{event.tr('.', '_')}") do
    expect(page).to have_text(first)
    expect(page.text).to include(second)
  end
end
