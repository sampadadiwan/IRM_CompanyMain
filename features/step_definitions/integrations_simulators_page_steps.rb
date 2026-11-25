# frozen_string_literal: true

# Simulators page (openspec/changes/integration-connections, design D17; business-rules § 8).
# Staff act on integration sessions signed in with #integration_sign_in (support and super users must
# answer two-factor, M8). Reused: integrations_steps.rb (entity flags, Slack connections, alerts),
# login.rb, common.rb, security_auth_b_steps.rb (impersonation_session_for).

module IntegrationsSimulatorsPageSteps
  def caphive_staff_entity
    @caphive_staff_entity ||= FactoryBot.create(:entity, entity_type: "Investment Fund", name: "CapHive Staff #{SecureRandom.hex(2)}")
  end

  # User#forbid_bad_role refuses add_role(:super) on purpose; production grants it in the DB
  # (same as security_events_steps.rb#se_grant_role)
  def grant_staff_role(user, role)
    if role == "super"
      role_row = Role.find_or_create_by!(name: "super")
      ActiveRecord::Base.connection.execute(
        ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", user.id, role_row.id])
      )
    else
      user.add_role(role)
    end
    user.reload
  end

  def staff_session_for(user)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    integration_sign_in(session, user)
  end

  def simulator_session
    @simulator_session || raise("No staff session — start with 'CapHive … signs in'")
  end

  def simulator_html
    Nokogiri::HTML5(simulator_session.response.body)
  end

  def follow_all(session)
    session.follow_redirect! while session.response.redirect?
  end

  def simulator_entity(name)
    Entity.find_by!(name:)
  end

  def simulated_connections_of(entity)
    IntegrationConnection.where(entity_id: entity.id, provider: "slack").to_a.select(&:simulated?)
  end
end
World(IntegrationsSimulatorsPageSteps)

Given("CapHive {string} user {string} signs in") do |role, first_name|
  user = FactoryBot.create(:user, entity: caphive_staff_entity, first_name:)
  grant_staff_role(user, role)
  @staff_user = user
  @simulator_session = staff_session_for(user)
end

Given("the support user has an enabled support mapping for {string}") do |entity_name|
  FactoryBot.create(:support_client_mapping, user: @staff_user, entity: simulator_entity(entity_name), enabled: true)
end

Given("there is a firm {string} with Integrations off") do |name|
  @gamma = FactoryBot.create(:entity, entity_type: "Investment Fund", name:)
end

When("staff open the Simulators page for {string}") do |entity_name|
  simulator_session.get "/integration_simulators", params: { entity_id: simulator_entity(entity_name).id }
end

When("staff open the Slack simulator tab for {string}") do |entity_name|
  simulator_session.get "/integration_simulators/tab/slack", params: { entity_id: simulator_entity(entity_name).id }
end

When("staff open the {string} simulator tab for {string}") do |key, entity_name|
  simulator_session.get "/integration_simulators/tab/#{key}", params: { entity_id: simulator_entity(entity_name).id }
end

When("staff create a simulated Slack connection for {string}") do |entity_name|
  simulator_session.post "/integration_simulators/connect", params: { provider: "slack", entity_id: simulator_entity(entity_name).id }
  @simulator_post_status = simulator_session.response.status
  follow_all(simulator_session)
end

When("staff click {string} on the simulated connection of {string}") do |button, entity_name|
  entity = simulator_entity(entity_name)
  connection = simulated_connections_of(entity).first
  path, extra = { "Refusal" => ["/integration_simulators/fail", { mode: "refused" }],
                  "Temporary failure" => ["/integration_simulators/fail", { mode: "transient" }],
                  "Recover" => ["/integration_simulators/recover", {}],
                  "Remove" => ["/integration_simulators/remove", {}] }.fetch(button)
  simulator_session.post path, params: { provider: "slack", entity_id: entity.id, connection_id: connection.id }.merge(extra)
  follow_all(simulator_session)
end

When("staff ask the page to fail the real connection {string}") do |name|
  connection = IntegrationConnection.find_by!(name:)
  simulator_session.post "/integration_simulators/fail",
                         params: { provider: "slack", entity_id: connection.entity_id, connection_id: connection.id, mode: "refused" }
  follow_all(simulator_session)
end

Then("the Simulators page shows a {string} tab") do |label|
  expect(simulator_html.at_css("#simulator_tab_#{label.downcase}")&.text.to_s).to include(label)
end

Then("the Slack simulator tab lists {string} as {string}") do |name, health|
  simulator_session.get "/integration_simulators/tab/slack", params: { entity_id: @last_simulated_entity_id } if @last_simulated_entity_id
  row = simulator_html.css("#simulator_pane_slack tbody tr").find { |tr| tr.text.include?(name) }
  expect(row).not_to be_nil, "#{name} not listed"
  expect(row.text).to include(health)
end

Then("the Slack simulator tab for {string} lists {string} as {string}") do |entity_name, name, health|
  simulator_session.get "/integration_simulators/tab/slack", params: { entity_id: simulator_entity(entity_name).id }
  row = simulator_html.css("#simulator_pane_slack tbody tr").find { |tr| tr.text.include?(name) }
  expect(row).not_to be_nil, "#{name} not listed"
  expect(row.text).to include(health)
end

Then("the Slack simulator tab for {string} does not list {string}") do |entity_name, name|
  simulator_session.get "/integration_simulators/tab/slack", params: { entity_id: simulator_entity(entity_name).id }
  expect(simulator_html.css("#simulator_pane_slack").text).not_to include(name)
end

Then("the staff page says {string}") do |text|
  expect(simulator_html.text.squish).to include(text)
end

Then("the staff page shows the Slack simulator note") do
  expect(simulator_html.at_css("#simulator_slack_note")).not_to be_nil
end

Then("{string} has {int} simulated Slack connection(s), connected by the staff user") do |entity_name, count|
  connections = simulated_connections_of(simulator_entity(entity_name))
  expect(connections.size).to eq(count)
  expect(connections.map(&:connected_by_id).uniq).to eq([@staff_user.id]) if count.positive?
end

Then("{string} has no simulated Slack connections") do |entity_name|
  expect(simulated_connections_of(simulator_entity(entity_name))).to be_empty
end

Then("the simulated connection of {string} is {string}") do |entity_name, status|
  expect(simulated_connections_of(simulator_entity(entity_name)).first.reload.status).to eq(status)
end

Then("{string} gets {int} {string} alert(s) for the simulated connection") do |first_name, count, kind|
  connection = simulated_connections_of(integration_entity).first
  user = User.find_by!(first_name:, entity_id: integration_entity.id)
  events = alerts_for(connection, kind)
  expect(Noticed::Notification.where(event_id: events.map(&:id), recipient: user).count).to eq(count)
end

Then("the staff request is refused") do
  status = simulator_session.response.status
  denied = status == 403 || simulator_session.response.redirect? || simulator_html.text.include?("Access Denied")
  follow_all(simulator_session)
  expect(denied || simulator_html.text.include?("Access Denied")).to be(true), "expected a refusal, got #{status}"
end

Then("the staff request is not found") do
  expect(simulator_session.response.status).to eq(404)
end

When("CapHive support signed in as me opens the Simulators page") do
  @simulator_session = impersonation_session_for(@user)
  @simulator_session.get "/integration_simulators"
end

When("I open the Simulators page") do
  visit "/integration_simulators"
end

# ── A firm's company admin (H24, X20, X24) ────────────────────────────────────────────────────────

Then("the Integrations page has a Simulators button") do
  visit integration_connections_path
  expect(page).to have_css("#integration_simulators_link")
end

Then("my Simulators page is fixed to {string}") do |entity_name|
  visit "/integration_simulators"
  expect(page).to have_no_css("#simulator_entity_id")
  within("#simulator_entity_summary") { expect(page).to have_text(entity_name) }
end

When("I create a simulated Slack connection from my Simulators page") do
  rack_browser.post "/integration_simulators/connect", provider: "slack", entity_id: integration_entity.id
  visit rack_browser.last_response.headers["Location"] if rack_browser.last_response.redirect?
end

When("I ask my Simulators page to create a simulated Slack connection for {string}") do |entity_name|
  rack_browser.post "/integration_simulators/connect", provider: "slack", entity_id: simulator_entity(entity_name).id
  visit rack_browser.last_response.headers["Location"] if rack_browser.last_response.redirect?
end

Then("{string} has {int} simulated Slack connection(s), connected by me") do |entity_name, count|
  connections = simulated_connections_of(simulator_entity(entity_name))
  expect(connections.size).to eq(count)
  expect(connections.map(&:connected_by_id).uniq).to eq([@user.id])
end

Then("that Simulators page is fixed to {string}") do |entity_name|
  follow_all(simulator_session)
  expect(simulator_html.at_css("#simulator_entity_id")).to be_nil
  expect(simulator_html.at_css("#simulator_entity_summary")&.text.to_s).to include(entity_name)
end

Given("my firm has a portfolio company {string}") do |name|
  make_portfolio_company(integration_entity, name)
end

When("I click Create simulated connection on my Simulators page's {string} tab") do |key|
  visit "/integration_simulators/tab/#{key}?entity_id=#{integration_entity.id}"
  click_button "simulator_connect_#{key}"
end

Then("{string} has a simulated Xero connection, connected by me") do |name|
  connection = IntegrationConnection.where(provider: "xero", owner: portfolio_company(name)).not_disconnected.sole
  expect(connection).to be_simulated
  expect(connection.connected_by_id).to eq(@user.id)
end

Given("the connection has a finished Activity entry and an account mapping") do
  IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "event_delivery",
                             trigger: "event", event_name: "capital_call.approved", status: "succeeded", attempts: 1,
                             queued_at: 1.hour.ago, started_at: 1.hour.ago, finished_at: 1.hour.ago, payload: {})
  IntegrationAccountMapping.create!(entity_id: @connection.entity_id, integration_connection: @connection, external_id: "acct-1",
                                    code: "200", name: "Sales", account_type: "REVENUE", status: "unmapped")
end

When("the connection is deleted") do
  @deleted_id = @connection.id
  IntegrationConnection.find(@deleted_id).destroy!
end

Then("the connection, its Activity entries and its account mappings are gone") do
  expect(IntegrationConnection.exists?(@deleted_id)).to be(false)
  expect(IntegrationSyncRun.where(integration_connection_id: @deleted_id)).to be_empty
  expect(IntegrationAccountMapping.where(integration_connection_id: @deleted_id)).to be_empty
end
