# frozen_string_literal: true

# Integration showcase (openspec/changes/integration-showcase/design.md › Worked examples).
# Reused: integrations_steps.rb (rack_browser, entity flags), integrations_simulators_page_steps.rb,
# tenant_isolation_batch1_steps.rb ("I am denied access", "there is another tenant …").

module IntegrationsShowcaseSteps
  def showcase_post(path, entity: integration_entity)
    rack_browser.post path, entity_id: entity.id
    if rack_browser.last_response.redirect?
      visit rack_browser.last_response.headers["Location"]
    else
      @scenarios_html = rack_browser.last_response.body
    end
  end

  def scenarios_page
    visit "/integration_simulators/scenarios?entity_id=#{integration_entity.id}"
    page
  end

  def latest_run(key)
    IntegrationShowcaseRun.where(entity_id: integration_entity.id, scenario_key: key).order(:id).last
  end
end
World(IntegrationsShowcaseSteps)

When("I prepare the showcase") do
  showcase_post "/integration_simulators/scenarios/prepare"
end

When("I prepare the showcase for {string}") do |name|
  showcase_post "/integration_simulators/scenarios/prepare", entity: Entity.find_by!(name:)
end

Given("the showcase is prepared") do
  IntegrationShowcaseSeed.new(entity: integration_entity, actor: @user).call
end

Then("I see the scenarios message {string}") do |text|
  expect(page.html + @scenarios_html.to_s).to include(CGI.escapeHTML(text))
end

Then("Alpha's showcase is ready with {string}, {int} LPs with commitments and a simulated Slack connection") do |fund_name, count|
  showcase = IntegrationShowcase.find_by!(entity_id: integration_entity.id)
  expect(showcase).to be_ready
  expect(showcase.fund.name).to eq(fund_name)
  expect(showcase.fund.capital_commitments.count).to eq(count)
  expect(showcase.slack_connection).to be_simulated
end

Then("the simulated Slack workspace has a user for every active user of Alpha") do
  connection = IntegrationShowcase.find_by!(entity_id: integration_entity.id).slack_connection
  emails = connection.integration_simulated_records.live.of_type("User").map { |r| r.fields["email"] }
  expect(emails).to match_array(integration_entity.employees.active.pluck(:email))
end

When("I open the Scenarios tab") do
  scenarios_page
end

Then("the scenario {string} says it needs {string}") do |key, label|
  within("#showcase_scenario_#{key}") { expect(page).to have_text("Needs: #{label}") }
end

Then("the scenario {string} says {string}") do |key, text|
  within("#showcase_coming_#{key}") { expect(page).to have_text(text) }
end

When("I step the scenario {string}") do |key|
  showcase_post "/integration_simulators/scenarios/#{key}/step"
end

When("I run all of the scenario {string}") do |key|
  showcase_post "/integration_simulators/scenarios/#{key}/run_all"
end

When("I reset the run of {string}") do |key|
  showcase_post "/integration_simulators/scenarios/#{key}/reset"
end

When("I run all of every available scenario") do
  IntegrationShowcaseCatalogue::SCENARIOS.each_key { |key| step %(I run all of the scenario "#{key}") }
end

Then("every available scenario has passed") do
  IntegrationShowcaseCatalogue::SCENARIOS.each_key do |key|
    run = latest_run(key)
    expect(run.status).to eq("passed"), "#{key}: #{run.results.reject { |r| r['ok'] }.inspect}"
  end
end

Then("step {int} of {string} passed with {string} in the CapHive column") do |number, key, text|
  result = latest_run(key).results[number - 1]
  expect(result).to include("ok" => true, "caphive" => text)
  scenarios_page
  within("#showcase_steps_#{key}") { expect(page).to have_text(text) }
end

Then("step {int} of {string} passed with {string} in the vendor column") do |number, key, text|
  result = latest_run(key).results[number - 1]
  expect(result).to include("ok" => true, "vendor" => text)
  scenarios_page
  within("#showcase_steps_#{key}") { expect(page).to have_text(text) }
end

Then("the run of {string} is {string}") do |key, status|
  expect(latest_run(key).status).to eq(status)
end

Then("the run of {string} is at step {int} of {int}") do |key, done, total|
  run = latest_run(key)
  expect(run.current_step).to eq(done)
  expect(IntegrationShowcaseCatalogue.fetch(key).steps.size).to eq(total)
end

Then("Alpha has {int} fund(s) named {string}") do |count, name|
  expect(Fund.where(entity_id: integration_entity.id, name:).count).to eq(count)
end

Then("the fund {string} has no capital calls and Alpha's other investors have no notes") do |name|
  fund = Fund.find_by!(entity_id: integration_entity.id, name:)
  expect(fund.capital_calls).to be_none
  showcase_ids = IntegrationShowcase.find_by!(entity_id: integration_entity.id).investor_ids
  others = Investor.where(entity_id: integration_entity.id).where.not(id: showcase_ids)
  expect(Note.where(owner: others.to_a)).to be_none
end

When("the message is deleted from the simulated channel before it is checked") do
  connection = IntegrationShowcase.find_by!(entity_id: integration_entity.id).slack_connection
  connection.integration_simulated_records.of_type("Message").delete_all
end

Then("the run of {string} has {int} step results") do |key, count|
  expect(latest_run(key).results.size).to eq(count)
end

Then("the run of {string} is {string} at step {int} with {string}") do |key, status, number, text|
  run = latest_run(key)
  expect(run.status).to eq(status)
  failed = run.results[number - 1]
  expect(failed["ok"]).to be(false)
  expect("#{failed['expected']} #{failed['got']}").to include(text)
end

Then("{string} has no showcase") do |name|
  expect(IntegrationShowcase.where(entity_id: Entity.find_by!(name:).id)).to be_none
end
