# frozen_string_literal: true

# Simulator console (openspec/changes/integration-simulated-systems/business-rules.md § 2).
# Reused: integrations_simulated_systems_steps.rb ("my entity has a simulated Slack connection",
# "I send a test message on it", "no request left CapHive"), integrations_steps.rb, common.rb.

module IntegrationsSimulatorConsoleSteps
  def console_records_path(type, **extra)
    integration_simulator_console_records_path(@connection, { record_type: type }.merge(extra))
  end

  def quoted_list(text)
    text.scan(/"([^"]*)"/).flatten
  end

  def live_records(type)
    @connection.reload.integration_simulated_records.live.of_type(type)
  end

  def fill_console_record(type, values)
    visit console_records_path(type)
    values.each do |name, value|
      field_id = "console_#{type}_#{name}"
      tag = page.first("##{field_id}", minimum: 0)
      if tag && (tag.tag_name != "select" || tag.has_css?("option[value='#{value}']", visible: :all))
        tag.tag_name == "select" ? tag.find("option[value='#{value}']", visible: :all).select_option : tag.set(value)
      else
        # E3, E4 — a field or value the form doesn't offer is posted directly, as a tampered form would
        @extra_fields = (@extra_fields || {}).merge(name => value)
      end
    end
  end

  def submit_console_record(type)
    if @extra_fields.present?
      rack_browser.post console_records_path(type), record: @extra_fields.merge(@form_values || {})
      visit rack_browser.last_response.headers["Location"]
      @extra_fields = nil
    else
      click_button "console_add_#{type}"
    end
  end
end
World(IntegrationsSimulatorConsoleSteps)

Given(/^the simulated channel has messages (.+)$/) do |list|
  quoted_list(list).each_with_index do |text, index|
    record = IntegrationSimulatedRecord.write!(@connection, "Message", { "channel" => "#simulated", "text" => text }, origin: "mock")
    record.update_columns(updated_at: (10 - index).minutes.ago)
  end
end

When("I open the console's {string} records") do |type|
  visit console_records_path(type)
end

Then(/^the console lists (.+) in that order$/) do |list|
  texts = quoted_list(list)
  positions = texts.map { |text| page.text.index(text) }
  expect(positions).not_to include(nil)
  expect(positions).to eq(positions.sort)
end

Then("the console has tabs {string}") do |labels|
  visit integration_simulator_console_path(@connection)
  labels.split(",").map(&:strip).each { |label| expect(page).to have_css(".nav-link", text: label) }
end

Given("a fault {string} is set for {string} call") do |kind, scope|
  IntegrationSimulatorFault.set!(@connection, kind:, scope:)
end

When("I reset the simulated system") do
  visit integration_simulator_console_path(@connection)
  click_button "simulator_reset_confirm"
end

Then("the simulated system holds only its starting data") do
  records = @connection.reload.integration_simulated_records.live
  expect(records.of_type("Message")).to be_none
  expect(records.of_type("Channel").map { |r| r.fields["name"] }).to eq(["#simulated"])
  expect(records.of_type("User").count).to eq(integration_entity.employees.active.count)
end

Then("no fault is set and the API log is empty") do
  expect(IntegrationSimulatorFault.current(@connection.reload)).to be_nil
  expect(@connection.integration_simulated_api_calls).to be_none
end

Then("no fault is set") do
  expect(IntegrationSimulatorFault.current(@connection.reload)).to be_nil
end

When("I add a {string} with {string} {string}") do |type, name, value|
  @form_values = { name => value }
  fill_console_record(type, @form_values)
  submit_console_record(type)
end

When("I add a {string} with {string} {string} and {string} {string}") do |type, name1, value1, name2, value2|
  @form_values = { name1 => value1, name2 => value2 }
  fill_console_record(type, @form_values)
  submit_console_record(type)
end

When("I add a {string} with {string} {string} and a text of {int} characters") do |type, name, value, length|
  @form_values = { name => value, "text" => "x" * length }
  fill_console_record(type, @form_values)
  submit_console_record(type)
end

Then("the console record {string} is from the console by Meera") do |text|
  record = live_records("Message").find { |r| r.fields["text"] == text }
  expect(record.origin).to eq("console")
  expect(record.updated_by).to eq(@user)
end

When("I edit the record {string} to {string} {string}") do |text, name, value|
  record = live_records("Message").find { |r| r.fields["text"] == text }
  visit console_records_path("Message", edit: record.id)
  find("#console_#{record.id}_#{name}").set(value)
  click_button "console_save_#{record.id}"
end

When("I delete the record {string}") do |text|
  record = live_records("Message").find { |r| r.fields["text"] == text }
  visit console_records_path("Message")
  within("#console_record_#{record.id}") { click_button "Delete" }
end

Then("the simulated system has no live message {string}") do |text|
  expect(live_records("Message").map { |r| r.fields["text"] }).not_to include(text)
end

Then("the simulated system has no channel {string}") do |name|
  expect(live_records("Channel").map { |r| r.fields["name"] }).not_to include(name)
end

Given("the simulated system is full") do
  now = Time.current
  existing = @connection.integration_simulated_records.live.count
  rows = Array.new(IntegrationSimulatorSchema::MAX_RECORDS - existing) do |i|
    { entity_id: @connection.entity_id, integration_connection_id: @connection.id, record_type: "Message",
      external_id: format("1700000000.%06d", i), fields: { "channel" => "#simulated", "text" => "filler #{i}" },
      origin: "mock", created_at: now, updated_at: now }
  end
  IntegrationSimulatedRecord.insert_all(rows)
end

When("I set the fault {string} for {string}") do |kind_label, scope_label|
  visit integration_simulator_console_faults_path(@connection)
  select kind_label, from: "console_fault_kind"
  select scope_label, from: "console_fault_scope"
  click_button "console_apply_fault"
end

Then("the console shows {string}") do |text|
  visit integration_simulator_console_path(@connection)
  expect(page).to have_text(text)
end

When("I clear the fault") do
  visit integration_simulator_console_faults_path(@connection)
  click_button "console_clear_fault"
end

When("its Slack client posts a test message to its webhook") do
  SlackClient.new(http: @connection.connector.http_for(@connection))
             .post_webhook(@connection.credentials_hash["webhook_url"], { text: @connection.connector.welcome_text(@connection) })
rescue IntegrationProvider::Error => e
  @error = e
end

Then("the client reports a temporary failure with retry after {int} seconds") do |seconds|
  expect(@error).to be_a(IntegrationProvider::Transient)
  expect(@error.retry_after).to eq(seconds)
end

Then("the newest API call shows status {int} and fault {string}") do |status, label|
  call = @connection.integration_simulated_api_calls.newest_first.first
  expect(call.status).to eq(status)
  expect(IntegrationSimulatorFault::KINDS[call.fault_applied]).to eq(label)
end

Then("the console shows the text {string} literally") do |text|
  expect(page).to have_text(text)
  expect(page).to have_no_css("#console_records_Message b")
end

Then("the simulated connection is still {string}") do |status|
  expect(@connection.reload.status).to eq(status)
end

# A missing or refused record shows the app's standard Access Denied page (WithAuthentication)
Then("the console request is not found") do
  expect(page).to have_text("Access Denied")
  expect(page).to have_no_css("#console_tab_api_calls")
end

# ── Security (X8–X10) ─────────────────────────────────────────────────────────────────────────────

When("I open the console of that connection") do
  visit integration_simulator_console_path(@connection)
end

Given("{string} has a simulated Slack connection") do |name|
  entity = Entity.find_by!(name:)
  set_entity_flag(entity, :enable_integrations)
  @beta_connection = IntegrationSimulation.new(execute: true, out: StringIO.new).connect("slack", entity.id).connection
  @connection = @beta_connection
end

When("CapHive support signed in as me opens the console of Alpha's simulated connection") do
  alpha = IntegrationConnection.where(entity_id: integration_entity.id).find(&:simulated?)
  @support_session = impersonation_session_for(@user)
  @support_session.get integration_simulator_console_path(alpha)
end

When("CapHive support signed in as me opens the console of Beta's simulated connection") do
  @support_session.get integration_simulator_console_path(@beta_connection)
end

Then("the support console request succeeds") do
  expect(@support_session.response.status).to eq(200)
end

Then("the support console request is refused") do
  @support_session.follow_redirect! while @support_session.response.redirect?
  expect(@support_session.response.body).to include("Access Denied")
end

Then("the showcase's Slack connection is {string} with no fault") do |status|
  connection = IntegrationShowcase.find_by!(entity_id: integration_entity.id).slack_connection
  expect(connection.status).to eq(status)
  expect(IntegrationSimulatorFault.current(connection)).to be_nil
end

# ── Capture from the simulated Slack (H9, H10) ──────────────────────────────────────────────────────

Given("there is an investor {string} in my entity") do |name|
  make_investor(integration_entity, name)
end

Given("capture is on for my simulated Slack connection") do
  @connection.update!(settings: @connection.settings_hash.merge("capture_enabled" => true))
end

def my_simulated_slack_user
  @connection.integration_simulated_records.live.of_type("User").find { |u| u.fields["email"] == @user.email }
end

When("I type {string} in the console as myself") do |text|
  visit console_records_path("Message")
  select my_simulated_slack_user.fields["name"], from: "slack_sim_command_user", match: :first
  fill_in "slack_sim_command_text", with: text.delete_prefix("/caphive").strip
  click_button "slack_sim_command_send"
end

When("I use Save to CapHive on {string} in the console as myself") do |text|
  visit console_records_path("Message")
  select my_simulated_slack_user.fields["name"], from: "slack_sim_shortcut_user", match: :first
  select text, from: "slack_sim_shortcut_message"
  click_button "slack_sim_shortcut_send"
end

Then("the console shows an open form with the text {string}") do |text|
  visit console_records_path("View")
  expect(find("#slack_sim_text").value).to eq(text)
end

When("I pick {string} in the console form and save") do |name|
  select name, from: "slack_sim_owner"
  click_button "slack_sim_form_save"
end
