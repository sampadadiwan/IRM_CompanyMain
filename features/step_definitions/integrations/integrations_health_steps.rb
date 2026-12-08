# frozen_string_literal: true

# Integrations health across firms (openspec/changes/integration-health-console/business-rules.md). Reused:
# integrations_simulators_page_steps.rb (staff sign-in, support mapping, firms), integrations_steps.rb (Slack connections).

module IntegrationsHealthSteps
  def health_html = Nokogiri::HTML5(simulator_session.response.body)

  def health_row(name)
    health_html.css("#integration_health_table tbody tr").find { |tr| tr.css("td")[2]&.text.to_s.include?(name) }
  end

  def make_crm_connection(entity, name:, status: "connected", error: nil, settings: {}, last_success_at: nil)
    IntegrationConnection.create!(entity:, owner: entity, provider: "salesforce", name:, status:, external_account_id: name,
                                  external_account_name: name, credentials: { "access_token" => "x" }.to_json, settings:,
                                  subscribed_events: [], connected_at: 10.days.ago, last_error: error, last_success_at:,
                                  first_failed_at: (1.hour.ago if status == "sync_failing"))
  end
end
World(IntegrationsHealthSteps)

Given("{string} has a Salesforce connection that is {string} with error {string}") do |firm, status, error|
  make_crm_connection(Entity.find_by!(name: firm), name: "Salesforce · beta", status:, error:, last_success_at: 2.hours.ago)
end

Given("my entity has a Salesforce connection last successful {int} days ago with {int} of {int} API calls used") do |days, used, max|
  make_crm_connection(integration_entity, name: "Salesforce · alpha", settings: { "api_usage" => { "used" => used, "max" => max } },
                                          last_success_at: days.days.ago)
end

Given("my entity has a simulated Slack connection that is {string}") do |status|
  create_slack_connection(integration_entity, channel: "#simulated", status:, simulated: true).update_columns(name: "Slack · #simulated (simulated)")
end

When("staff open the Integrations health page") do
  simulator_session.get "/integrations/health"
  expect(simulator_session.response.status).to eq(200)
end

When("staff open the Integrations health page for {string}") do |issue|
  simulator_session.get "/integrations/health", params: { issue: }
end

When("staff open the Integrations health page with healthy connections") do
  simulator_session.get "/integrations/health", params: { all: "1" }
end

When("staff open the Integrations health page including simulated") do
  simulator_session.get "/integrations/health", params: { simulated: "1" }
end

When("CapHive support signed in as me opens the Integrations health page") do
  @simulator_session = impersonation_session_for(@user)
  @simulator_session.get "/integrations/health"
end

Then("the health page lists {string} of {string} needing {string}") do |name, firm, issues|
  row = health_row(name)
  expect(row).to be_present, "no row for #{name}"
  cells = row.css("td")
  expect(cells[0].text).to include(firm)
  expect(cells[4].css(".badge").map { |b| b.text.strip }).to eq(issues.split(",").map(&:strip).compact_blank)
end

Then("the health page does not list {string}") do |name|
  expect(health_row(name)).to be_nil
end

Then("the health page lists only {string}") do |name|
  names = health_html.css("#integration_health_table tbody tr").map { |tr| tr.css("td")[2].text.strip }
  expect(names.size).to eq(1)
  expect(names.first).to include(name)
end

Then("the health count {string} is {int}") do |label, count|
  key = IntegrationHealth::ISSUES.key(label)
  expect(health_html.at_css("#integration_health_stat_#{key} .fs-4").text.strip).to eq(count.to_s)
end

Then("the health page is refused") do
  expect(simulator_session.response.status).to be_in([302, 403, 404])
  expect(simulator_session.response.body).not_to include("integration_health_table")
end

When("I open the Integrations health page myself") do
  visit integration_health_path
end
