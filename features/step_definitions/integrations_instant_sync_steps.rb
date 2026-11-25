# frozen_string_literal: true

# Instant sync (openspec/changes/integration-instant-sync/business-rules.md). Reused: integrations_steps.rb,
# integrations_events_steps.rb ("that connection is …"), integrations_simulators_page_steps.rb, security_auth_b_steps.rb.

module IntegrationsInstantSyncSteps
  def push_conn = (@push_connection || raise("no connection")).reload

  def push!(connection, headers: {}, body: nil)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.post integration_push_path(connection.is_a?(Integer) ? connection : connection.id), params: body.to_s,
                                                                                                headers: { "CONTENT_TYPE" => "application/json" }.merge(headers)
    @push_response = session.response
  end

  def enable_push(connection) = IntegrationPush.enable!(connection, @user)
end
World(IntegrationsInstantSyncSteps)

Given("my entity has a simulated {string} connection") do |key|
  @connection = @push_connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @user).connect(key, integration_entity.id).connection
end

Given("my entity has a second simulated {string} connection with Instant sync on") do |_key|
  @second = IntegrationConnection.create!(push_conn.attributes.except("id", "created_at", "updated_at", "name", "external_account_id")
                                                   .merge("name" => "Salesforce · second", "external_account_id" => "second"))
  @second_token = enable_push(@second)
end

Given("Instant sync is on") do
  @old_token = @push_token = enable_push(push_conn)
end

When("I turn on Instant sync") do
  visit push_tab_integration_connection_path(push_conn)
  click_button "integration_push_enable"
end

When("I issue a new Instant sync token") do
  visit push_tab_integration_connection_path(push_conn)
  click_button "integration_push_enable"
  @push_token = find("#integration_push_token").text.delete_prefix("X-CapHive-Token: ")
end

When("I turn off Instant sync") do
  visit push_tab_integration_connection_path(push_conn)
  click_button "integration_push_disable"
end

When("I open the Instant sync tab again") do
  visit push_tab_integration_connection_path(push_conn)
end

Then("I see the push address and a token starting {string}") do |prefix|
  expect(find("#integration_push_url").text).to eq("http://localhost:3000/integrations/push/#{push_conn.id}").or end_with("/integrations/push/#{push_conn.id}")
  @push_token = find("#integration_push_token").text.delete_prefix("X-CapHive-Token: ")
  expect(@push_token).to start_with(prefix)
  expect(IntegrationPush.valid?(push_conn, @push_token)).to be(true)
  expect(push_conn.credentials_hash.to_json).not_to include(@push_token)
end

Then("I see the steps {string}") do |titles|
  titles.split(",").map(&:strip).each { |title| expect(find("#integration_push_steps")).to have_text(title) }
end

Then("the token is no longer shown") do
  expect(page).to have_no_css("#integration_push_token")
  expect(page.html).not_to include(@push_token)
end

When("the CRM pushes with the token") { push!(push_conn, headers: { "X-CapHive-Token" => @push_token }) }
When("the CRM pushes with the old token") { push!(push_conn, headers: { "X-CapHive-Token" => @old_token }) }
When("the CRM pushes with the token {string}") { |token| push!(push_conn, headers: { "X-CapHive-Token" => token }) }
When("the CRM pushes with the token as a Bearer token") { push!(push_conn, headers: { "Authorization" => "Bearer #{@push_token}" }) }
When("the CRM pushes to the second connection with the first connection's token") { push!(@second, headers: { "X-CapHive-Token" => @push_token }) }
When("the CRM pushes to connection {int} with the token") { |id| push!(id, headers: { "X-CapHive-Token" => @push_token }) }

When("the CRM pushes with the token and a body claiming a won deal {string}") do |name|
  body = { "Opportunity" => { "Name" => name, "IsWon" => true, "Amount" => 1_000_000 } }.to_json
  push!(push_conn, headers: { "X-CapHive-Token" => @push_token }, body:)
end

Then("the push is answered {int} {string}") do |status, state|
  expect(@push_response.status).to eq(status)
  expect(JSON.parse(@push_response.body)["status"]).to eq(state)
end

Then("the push is answered {int}") do |status|
  expect(@push_response.status).to eq(status)
end

Then("the connection has {int} {string} entr(y)(ies) {string}") do |count, label, result|
  runs = push_conn.integration_sync_runs.select { |r| r.display_event == label }
  expect(runs.size).to eq(count)
  expect(runs.map(&:display_status).uniq).to eq([result]) if count.positive?
end

Then("the connection has {int} {string} entries") do |count, label|
  expect(push_conn.integration_sync_runs.count { |r| r.display_event == label }).to eq(count)
end

Then("the Instant sync tab says {string}") do |text|
  visit push_tab_integration_connection_path(push_conn)
  expect(find("#integration_push_state")).to have_text(text)
end

When("the CRM pushes {int} times within a minute") do |times|
  @enqueued = []
  original = IntegrationPassJob.queue_adapter
  adapter = ActiveJob::QueueAdapters::TestAdapter.new
  IntegrationPassJob.queue_adapter = adapter
  begin
    times.times { push!(push_conn, headers: { "X-CapHive-Token" => @push_token }) }
    @enqueued = adapter.enqueued_jobs.select { |j| j["job_class"] == "IntegrationPassJob" || j[:job] == IntegrationPassJob }
  ensure
    IntegrationPassJob.queue_adapter = original
  end
end

Then("{int} fetch was started at once and {int} a minute later") do |now, later|
  at_once = @enqueued.count { |j| j[:at].nil? }
  delayed = @enqueued.count { |j| j[:at].present? }
  expect([at_once, delayed]).to eq([now, later])
end

When("I open that connection") do
  visit integration_connection_path(@connection)
end

Then("there is no Instant sync tab") do
  expect(page).to have_no_css("#connection_tab_push")
end

Then("no review item names {string}") do |name|
  expect(IntegrationReviewItem.where(integration_connection_id: push_conn.id).to_a.map(&:fields).to_json).not_to include(name)
end

When("CapHive support signed in as me turns on Instant sync") do
  session = impersonation_session_for(@user)
  session.post push_enable_integration_connection_path(push_conn)
end

When("I post Turn on Instant sync directly") do
  rack_browser.post push_enable_integration_connection_path(push_conn)
end

Then("the Instant sync token is unchanged") do
  expect(IntegrationPush.valid?(push_conn, @push_token)).to be(true)
end
