# frozen_string_literal: true

# Each integration switched on per firm (openspec/changes/integration-entitlements/business-rules.md). Reused:
# integrations_steps.rb (pages, Slack connections), integrations_events_steps.rb (the call, Activity),
# integrations_teams_steps.rb (Teams form), integrations_xero_steps.rb (companies, founder links, fetch).

module IntegrationsEntitlementsSteps
  def set_integration(key, on:)
    entity = integration_entity
    entity.enabled_integrations.public_send(on ? :set : :unset, key.to_sym)
    Entity.where(id: entity.id).update_all(enabled_integrations: entity.read_attribute(:enabled_integrations))
  end

  def support_emails(subject)
    ActionMailer::Base.deliveries.select { |m| m.subject == subject && Array(m.to).include?(ENV.fetch("SUPPORT_EMAIL_TO", "support@caphive.com")) }
  end
end
World(IntegrationsEntitlementsSteps)

Before("@integration_stubs") { ActionMailer::Base.deliveries.clear }

Given("{string} is switched off for my firm") { |key| set_integration(key, on: false) }
Given("{string} is switched on for my firm") { |key| set_integration(key, on: true) }

Given("I asked to enable {string} {int} days ago") do |key, days|
  provider = IntegrationProviders.fetch(key)
  travel_to(days.days.ago) { IntegrationEnableRequests.record!(integration_entity, provider, @user) }
  ActionMailer::Base.deliveries.clear
end

When("I ask to enable {string}") do |key|
  within("#integration_catalogue_#{key}") { click_button "integration_request_enable_#{key}" }
end

When("I post Ask to enable {string} directly") do |key|
  page.driver.submit :post, request_enable_integration_connections_path(provider: key), {}
end

When("CapHive support signed in as me posts Ask to enable {string}") do |key|
  session = impersonation_session_for(@user)
  session.post request_enable_integration_connections_path(provider: key)
end

Then("the {string} card says {string} with Ask to enable and no connect button") do |key, text|
  within("#integration_catalogue_#{key}") do
    expect(page).to have_text(text)
    expect(page).to have_button("integration_request_enable_#{key}")
    expect(page).to have_no_css("#integration_connect_#{key}")
  end
end

Then("the {string} card says {string}") do |key, text|
  visit integration_connections_path
  within("#integration_catalogue_#{key}") { expect(page).to have_text(text) }
end

Then("the {string} card has a connect button") do |key|
  within("#integration_catalogue_#{key}") { expect(page).to have_css("#integration_connect_#{key}") }
end

Then("CapHive support gets {int} email(s) {string} replying to Meera") do |count, subject|
  mails = support_emails(subject)
  expect(mails.size).to eq(count)
  expect(Array(mails.first.reply_to)).to eq([@user.email]) if count.positive?
end

Then("{string} has no Activity entries") do |name|
  expect(IntegrationSyncRun.where(integration_connection_id: connection_named(name).id)).to be_none
end

Then("the health is {string}") do |label|
  expect(find("[id^='health_integration_connection_']", match: :first).text).to eq(label)
end

Given("{string} has a real Xero connection") do |name|
  @xero_connection = @connection = connect_simulated_xero(portfolio_company(name))
  @xero_connection.update_columns(settings: @xero_connection.settings_hash.except("simulated"))
end

Then("the newest pass is {string} with {string}") do |status, message|
  run = IntegrationSyncRun.where(integration_connection_id: xero_conn.id, kind: "pass").order(:id).last
  expect([run.status, run.error_message]).to eq([status, message])
end

When("I add the simulated channel {string}") do |name|
  fill_in "integration_webhook_name", with: name
  click_button "integration_webhook_add"
  @connection = IntegrationConnection.where(entity_id: integration_entity.id).order(:id).last
end

When("I post a Slack connect directly") do
  page.driver.submit :post, integration_connect_path("slack"), {}
end

Then("I am sent back with {string}") do |text|
  expect(page).to have_current_path(integration_connections_path)
  expect(page).to have_text(text)
end

Given("a Xero connect link was sent for {string} to {string}") do |name, email|
  @connect_link, @connect_link_token = IntegrationConnectLink.issue!(entity: integration_entity, investor: portfolio_company(name), provider: "xero",
                                                                     email:, user: @user)
end

When("the founder opens the link and starts") do
  founder do
    visit connect_link_path(connect_link_token)
    click_button "connect_link_start"
  end
end

# ── About pages (H4, H5, X5) ─────────────────────────────────────────────────────────────────────

When("I open the About page of {string}") do |key|
  visit integration_system_path(key)
end

Then("the About page shows {string} and {string}") do |badge, text|
  expect(find("#integration_system_enabled").text).to eq(badge)
  expect(find("#integration_system_about")).to have_text(text)
end

Then("the About details list {string} and the events {string}") do |direction, events|
  within("#integration_system_details") do
    expect(page).to have_text(direction)
    events.split(",").map(&:strip).each { |event| expect(page).to have_css("li", text: event) }
  end
end

Then("the About details list {string} and {string}") do |first, second|
  within("#integration_system_details") { expect(page).to have_text(first).and have_text(second) }
end

Then("the About page lists the connection {string}") do |name|
  within("#integration_system_connections") { expect(page).to have_link(name) }
end

Then("the About page offers {string}") do |label|
  within("#integration_system_actions") { expect(page).to have_css("#integration_system_connect", text: label) }
end

When("I ask to enable it from the About page") do
  click_button "integration_system_request_enable"
end

Then("the page is not found") do
  expect(page.status_code).to eq(404)
end

When("I post a Tally connection for {string} named {string} directly") do |company, name|
  page.driver.submit :post, tally_connections_path, { owner_id: portfolio_company(company).id, company_name: name }
end

Then("{string} has no Tally connection") do |company|
  expect(IntegrationConnection.where(provider: "tally", owner: portfolio_company(company))).to be_none
end
