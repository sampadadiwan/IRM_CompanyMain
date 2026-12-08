# frozen_string_literal: true

# rake integrations:live:* (IntegrationLiveCheck, IntegrationLiveReport). Reused: integrations_webhook_steps.rb
# (create_webhook_endpoint), webhook_stubs.rb (DNS and endpoint stubs), integrations_simulated_systems_steps.rb.

module IntegrationsLiveSteps
  def run_live_task(command, execute: false)
    Rails.application.load_tasks unless Rake::Task.task_defined?("integrations:live:readiness")
    command = command.gsub("{real}", @live_connection&.id.to_s).gsub("{simulated}", @connection&.id.to_s)
    name, args = command.match(/\A([^\[]+)(?:\[(.*)\])?\z/).captures
    execute ? ENV["EXECUTE"] = "1" : ENV.delete("EXECUTE")
    output = StringIO.new
    saved = $stdout
    $stdout = output
    @live_abort = nil
    begin
      Rake::Task[name].reenable
      Rake::Task[name].invoke(*args.to_s.split(","))
    rescue SystemExit => e
      @live_abort = e.message
    ensure
      $stdout = saved
      ENV.delete("EXECUTE")
    end
    @live_output = output.string
  end
end
World(IntegrationsLiveSteps)

Given("a real webhook endpoint {string} at {string}") do |name, url|
  @live_url = url
  @live_connection = create_webhook_endpoint(integration_entity, name:, url:)
end

Given("the receiver answers {int}") do |status|
  stub_webhook_endpoint(@live_url, { status:, body: "" })
end

When("I run the live task {string}") do |command|
  run_live_task(command)
end

When("I run the live task {string} with EXECUTE=1") do |command|
  run_live_task(command, execute: true)
end

Then("the live task output includes {string}") do |text|
  expect(@live_output).to include(text)
end

Then("the live task output does not include {string}") do |text|
  expect(@live_output).not_to include(text)
end

Then("the live task did not abort") do
  expect(@live_abort).to be_nil
end

Then("the live task aborted with {string}") do |text|
  expect(@live_abort.to_s).to include(text)
end

Then("no request reached the receiver") do
  expect(webhook_requests).to be_empty
end

Then("{int} request(s) reached the receiver") do |count|
  expect(webhook_requests.size).to eq(count)
end

Then("the real connection has a {string} Activity entry that {string}") do |kind, status|
  expect(@live_connection.integration_sync_runs.where(kind:).pluck(:status)).to eq([status])
end

Then("the real connection is {string}") do |status|
  expect(@live_connection.reload.status).to eq(status)
end

Then("the report includes {string}") do |text|
  @live_report ||= Rails.root.join(@live_output[%r{tmp/integration_live/\S+\.md}]).read
  expect(@live_report).to include(text)
end

Then("the report does not include the signing secret") do
  @live_report ||= Rails.root.join(@live_output[%r{tmp/integration_live/\S+\.md}]).read
  expect(@live_report).not_to include(@webhook_secrets.first)
end

When("I visit the real connection's page") do
  visit integration_connection_path(@live_connection)
end
