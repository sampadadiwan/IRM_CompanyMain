# frozen_string_literal: true

# Two-way read-back for HubSpot and Dynamics 365 (openspec/changes/crm-two-way-read-back/business-rules.md). Reused:
# integrations_crm_steps.rb ({crm}, crm_connection, crm_records, crm_account, crm_spec, crm_calls, crm_passes,
# crm_other_session, crm_post, "all showcase LPs are matched…", "all {crm} figures were sent", "I click Sync now…"),
# integrations_salesforce_steps.rb (showcase calls), integrations_events_steps.rb ("… gets 1 … alert").

module IntegrationsCrmTwoWaySteps
  # The figures these scenarios edit, by CRM (the connectors' default mapping)
  FIGURES = { "HubSpot" => { "called" => "called", "committed" => "committed" },
              "Dynamics 365" => { "called" => "cap_called", "committed" => "cap_committed" } }.freeze

  def crm_figure(label, figure) = FIGURES.fetch(label).fetch(figure)

  def crm_investor(name) = Investor.find_by!(entity_id: integration_entity.id, investor_name: name)

  # The live CapHive commitment record of an investor in the simulated CRM (nil when there is none)
  def crm_commitment_record(label, name)
    spec = crm_spec(label)
    ids = CapitalCommitment.where(investor_id: crm_investor(name).id).pluck(:id).map { |id| "CH-#{id}" }
    crm_records(label, spec[:object]).find { |r| ids.include?(r.fields[spec[:id_field]]) }
  end

  def crm_commitment_record!(label, name) = crm_commitment_record(label, name) || raise("no #{label} record for #{name}")

  # What CapHive sends now for that investor's commitment
  def crm_row(label, name)
    rows, = IntegrationCrmRows.for(crm_connection(label), CapitalCommitment.where(investor_id: crm_investor(name).id))
    rows.first
  end

  def crm_account_link(label, name) = IntegrationMatcher.links(crm_connection(label)).find_by(local_id: crm_investor(name).id)

  def crm_calls_since_mark(label) = crm_calls(label).where(id: (@crm_mark.to_i + 1)..)
end
World(IntegrationsCrmTwoWaySteps)

# ── Given: what someone did in the CRM ───────────────────────────────────────────────────────────

Given("{string}'s {crm} record has its {word} figure edited to {string}") do |name, label, figure, value|
  record = crm_commitment_record!(label, name)
  record.update!(fields: record.fields.merge(crm_figure(label, figure) => value))
end

# HubSpot answers numbers as text and Dynamics money as a decimal: "250000.00" is the same figure as 250000
Given("{string}'s {crm} record has its {word} figure stored with two decimals") do |name, label, figure|
  record = crm_commitment_record!(label, name)
  field = crm_figure(label, figure)
  record.update!(fields: record.fields.merge(field => format("%.2f", record.fields[field].to_d)))
end

Given("{string}'s {crm} record is deleted there") do |name, label|
  crm_commitment_record!(label, name).update!(deleted_at: Time.current)
end

Given("{string}'s {crm} account is deleted there") do |name, label|
  crm_records(label, crm_spec(label)[:account]).find_by!(external_id: crm_account_link(label, name).external_id).update!(deleted_at: Time.current)
end

Given("Put right edits is switched off on the {crm} connection") do |label|
  connection = crm_connection(label)
  visit integration_connection_path(connection)
  expect(page).to have_css("#integration_correct_edits", text: "Put right edits made in #{label}")
  expect(page).to have_checked_field("integration_correct_edits_toggle")
  page.driver.submit :patch, correct_edits_integration_connection_path(connection), correct_edits: "0"
  expect(crm_connection(label).settings_hash["correct_edits"]).to be(false)
  visit integration_connection_path(connection)
  expect(page).to have_unchecked_field("integration_correct_edits_toggle")
end

# ── When ─────────────────────────────────────────────────────────────────────────────────────────

When("a {crm} sync runs") do |label|
  @connection = crm_connection(label)
  @crm_mark = crm_calls(label).maximum(:id).to_i
  IntegrationPassJob.perform_now(@connection.id, "manual", @user.id)
end

When("I note the {crm} API log") do |label|
  @connection = crm_connection(label)
  @crm_mark = crm_calls(label).maximum(:id).to_i
end

When("I edit {string}'s {crm} record's {word} figure to {string} in the console") do |name, label, figure, value|
  connection = crm_connection(label)
  record = crm_commitment_record!(label, name)
  visit integration_simulator_console_records_path(connection, record_type: crm_spec(label)[:object], edit: record.id)
  find("#console_#{record.id}_#{crm_figure(label, figure)}").set(value)
  click_button "console_save_#{record.id}"
  expect(crm_commitment_record!(label, name).fields[crm_figure(label, figure)].to_d).to eq(value.to_d)
end

When("I mark {string}'s Dynamics 365 account merged in the console") do |name|
  connection = crm_connection("Dynamics 365")
  record = crm_records("Dynamics 365", "account").find_by!(external_id: crm_account_link("Dynamics 365", name).external_id)
  visit integration_simulator_console_records_path(connection, record_type: "account", edit: record.id)
  find("#console_#{record.id}_merged").select("Yes")
  click_button "console_save_#{record.id}"
  expect(record.reload.fields["merged"]).to be(true).or eq("true")
end

When("I resend all figures on the {crm} connection") do |label|
  connection = crm_connection(label)
  visit integration_connection_path(connection)
  expect(page).to have_button("confirm_resend_#{connection.id}")
  click_button "confirm_resend_#{connection.id}"
end

# ── Then ─────────────────────────────────────────────────────────────────────────────────────────

Then("{string}'s {crm} record has its {word} figure as in CapHive") do |name, label, figure|
  field = crm_figure(label, figure)
  expect(crm_commitment_record!(label, name).fields[field].to_d).to eq(crm_row(label, name).fields[field].to_d)
end

Then("{string}'s {crm} record has its {word} figure still {string}") do |name, label, figure, value|
  expect(crm_commitment_record!(label, name).fields[crm_figure(label, figure)].to_d).to eq(value.to_d)
end

Then("{string}'s {crm} record is linked to its {crm} account") do |name, label, _again|
  spec = crm_spec(label)
  expect(crm_commitment_record!(label, name).fields[spec[:account_link]]).to eq(crm_account_link(label, name).external_id)
end

Then("{string}'s {crm} record is still deleted") do |name, label|
  expect(crm_commitment_record(label, name)).to be_nil
end

Then("{string} is not matched on the {crm} connection") do |name, label|
  expect(crm_account_link(label, name)).to be_nil
end

Then("the newest {crm} pass is {string} with detail containing {string}") do |label, result, text|
  run = crm_passes(label).last
  expect(run.display_status).to eq(result)
  expect(run.error_message.to_s).to include(text)
end

Then("the newest {crm} pass is {string} with {int} written and detail containing {string}") do |label, result, written, text|
  run = crm_passes(label).last
  expect([run.display_status, run.written_count]).to eq([result, written])
  expect(run.error_message.to_s).to include(text)
end

Then("the newest {crm} pass has no detail") do |label|
  run = crm_passes(label).last
  expect([run.display_status, run.error_message]).to eq(["Completed", nil])
end

Then("the {crm} sync sent no figures") do |label|
  expect(crm_calls_since_mark(label).where("url LIKE ?", crm_spec(label)[:figures_url])).to be_none
end

Then("the {crm} sync read the sent records back by their CapHive id") do |label|
  calls = crm_calls_since_mark(label)
  if label == "HubSpot"
    reads = calls.where("url LIKE ?", "%/crm/v3/objects/p_caphive_commitment/batch/read%").to_a
    expect(reads.map { |c| JSON.parse(c.request_body.to_s)["idProperty"] }.uniq).to eq(["caphive_id"])
  else
    expect(calls.where("url LIKE ?", "%/cap_commitments?%cap_caphiveid%")).to exist
  end
end

Then("an email {string} was sent to Meera") do |subject|
  mails = ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(@user.email) && m.subject == subject }
  expect(mails.size).to eq(1)
  expect(mails.first.body.encoded).to include("tab=matches")
end

# ── Security (X1, X2) ────────────────────────────────────────────────────────────────────────────

When(/^(an admin of another firm|an employee of my firm) switches Put right edits off and resends all figures on my (HubSpot|Dynamics 365) connection$/) do |who, label|
  session = who.start_with?("an admin") ? crm_other_session(:company_admin, other_firm: true) : crm_other_session(:employee)
  connection = crm_connection(label)
  @runs_before = connection.integration_sync_runs.count
  @crm_statuses = [
    crm_post(session, :patch, correct_edits_integration_connection_path(connection), correct_edits: "0").first,
    crm_post(session, :post, send_all_integration_connection_path(connection), force: "1").first
  ]
end

Then("Put right edits is still on and nothing was resent on the {crm} connection") do |label|
  connection = crm_connection(label)
  expect(connection.settings_hash["correct_edits"]).not_to eq(false)
  expect(connection.integration_sync_runs.count).to eq(@runs_before)
end
