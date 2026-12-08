# frozen_string_literal: true

# Business events, Slack messages and Activity (openspec/changes/integration-connections/business-rules.md
# § 3–5). Reused: integrations_steps.rb (create_slack_connection, alerts_for, "my entity has a Slack
# connection to …", "the connection … is …", "a security event … is recorded"), security_auth_b_steps.rb
# (impersonation_session_for), common.rb.

module IntegrationsEventsSteps
  WEBHOOK = "https://hooks.slack.com/services/x"

  def event_fund = @event_fund
  def event_call = @event_call

  # One real LP (investor, approved KYC, commitment — through the app's services) and plain rows for
  # the rest of the call's remittances, enough for "n of m investors paid"
  def create_event_lp(fund, name)
    entity = fund.entity
    email = "lp+#{Digest::MD5.hexdigest(name).first(8)}@example.com"
    investor_entity = Entity.create!(name:, entity_type: "Investor", primary_email: email)
    investor = entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email, city: "Mumbai")
    kyc = InvestorKyc.new(entity:, investor:, full_name: name, kyc_type: "non_individual", residency: "domestic",
                          PAN: Digest::MD5.hexdigest(email)[0, 10].upcase, address: "1 Demo Street", corr_address: "1 Demo Street",
                          bank_name: "Demo Bank", bank_branch: "Mumbai", bank_account_type: "Current", bank_account_number: "123456789012",
                          ifsc_code: "DEMO0000001", birth_date: Date.new(1975, 1, 1), verified: true, submission_status: "verified")
    kyc.skip_cf_before_save = true if kyc.respond_to?(:skip_cf_before_save=)
    kyc.save!
    commitment = CapitalCommitment.new(entity:, fund:, investor:, investor_kyc: kyc, folio_id: "RHEA-01", unit_type: "A",
                                       fund_close: "First Close", folio_currency: fund.currency, commitment_date: 1.year.ago.to_date,
                                       orig_folio_committed_amount_cents: 50_000_000_00, onboarding_completed: true)
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise "commitment: #{commitment.errors.full_messages.to_sentence}" unless result.success?

    commitment
  end

  def remittance_row(commitment, status:, cents:, name:)
    now = Time.current
    { entity_id: commitment.entity_id, fund_id: commitment.fund_id, capital_call_id: event_call.id, capital_commitment_id: commitment.id,
      investor_id: commitment.investor_id, status:, call_amount_cents: cents, collected_amount_cents: status == "Paid" ? cents : 0,
      investor_name: name, created_at: now, updated_at: now }
  end

  def rhea_remittance
    CapitalRemittance.find(@rhea_remittance_id)
  end

  def connection_named(name)
    IntegrationConnection.find_by!(name:)
  end

  def runs_for(name, event_label)
    connection_named(name).integration_sync_runs.order(:id).to_a.select { |run| run.display_event == event_label }
  end

  def posted_messages
    @posted_messages ||= []
  end

  # Every webhook POST is recorded (body parsed), then answered with the scripted responses in turn
  def stub_webhook(*responses)
    calls = 0
    stub_request(:post, WEBHOOK).to_return do |request|
      posted_messages << JSON.parse(request.body)
      response = responses[[calls, responses.size - 1].min]
      calls += 1
      response
    end
  end

  def last_message
    @last_message = posted_messages.last
  end

  def text_elements(message)
    message["blocks"].first["elements"].first["elements"]
  end

  def approve(record)
    record.approved = true
    record.save!(validate: false)
  end
end
World(IntegrationsEventsSteps)

# X12 — perform_later raises while the flag is set, as it would with Redis down
module IntegrationsQueueDown
  def perform_later(*)
    raise Redis::CannotConnectError, "queue down" if Thread.current[:integrations_queue_down]

    super
  end
end
IntegrationDeliveryJob.singleton_class.prepend(IntegrationsQueueDown)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("Alpha has the fund {string} with call {string} of {int} {word} due on {string}") do |fund, call, rupees, currency, due|
  entity = integration_entity
  start = 1.year.ago.to_date
  @event_fund = Fund.create!(entity:, name: fund, currency:, unit_types: "A", category: "Category II", start_date: start,
                             first_close_date: start, details: "Integration events")
  @event_call = CapitalCall.new(entity:, fund: @event_fund, name: call, call_basis: "Upload", due_date: Date.parse(due),
                                call_date: Date.parse(due) - 2.weeks, fund_closes: ["All"], call_amount_cents: rupees * 100,
                                approved: false, send_call_notice_flag: false)
  @event_call.save!(validate: false)
end

Given("the call has {int} remittances, {int} of them paid, and Rhea Family Trust's {int} is pending") do |total, paid, rupees|
  commitment = create_event_lp(event_fund, "Rhea Family Trust")
  others = Array.new(total - 1) do |i|
    remittance_row(commitment, status: i < paid ? "Paid" : "Pending", cents: 1_000_000_00, name: "LP #{i + 2}")
  end
  CapitalRemittance.insert_all!(others)
  CapitalRemittance.insert_all!([remittance_row(commitment, status: "Pending", cents: rupees * 100, name: "Rhea Family Trust")])
  @rhea_remittance_id = CapitalRemittance.where(capital_call_id: event_call.id, investor_name: "Rhea Family Trust").pick(:id)
end

Given("the fund has a distribution {string} of {int}") do |title, rupees|
  @event_distribution = CapitalDistribution.new(entity: event_fund.entity, fund: event_fund, title:, gross_amount_cents: rupees * 100,
                                                distribution_date: Time.zone.today + 1.week, approved: false)
  @event_distribution.save!(validate: false)
end

Given("Slack accepts webhook messages") do
  stub_webhook({ status: 200, body: "ok" })
end

Given("Slack answers the webhook with {int} {string}") do |status, body|
  stub_webhook({ status:, body: })
end

Given("Slack answers the webhook with {int} every time") do |status|
  stub_webhook({ status:, body: "service_unavailable" })
end

Given("Slack answers the webhook with {int} Retry-After {int} once, then {int}") do |first, after, second|
  stub_webhook({ status: first, body: "rate_limited", headers: { "Retry-After" => after.to_s } }, { status: second, body: "ok" })
end

Given("my entity has a Slack connection to {string} subscribed to {string}") do |channel, events|
  @connection = create_slack_connection(integration_entity, channel:, events: events.split(",").map(&:strip))
end

Given("my entity has Slack connections {string} and {string} subscribed to {string}") do |first, second, events|
  keys = events.split(",").map(&:strip)
  [first, second].each { |channel| create_slack_connection(integration_entity, channel:, events: keys) }
end

Given("that connection is {string}") do |status|
  @connection.update_columns(status:, paused_at: (Time.current if status == "paused"))
end

Given("that connection is subscribed to {string}") do |events|
  @connection.update_columns(subscribed_events: events.split(",").map(&:strip))
end

Given("{string} is {string} and {string} is {string}") do |first, first_status, second, second_status|
  connection_named(first).update_columns(status: first_status)
  connection_named(second).update_columns(status: second_status)
end

Given("the entity has integrations switched off") do
  set_entity_flag(integration_entity, :enable_integrations, on: false)
end

Given("investor details are on for {string}") do |name|
  connection = connection_named(name)
  connection.update!(settings: connection.settings_hash.merge("include_investor_details" => true,
                                                              "investor_details_changed_by" => @user.full_name,
                                                              "investor_details_changed_at" => Time.current.iso8601))
end

Given("the fund is renamed {string}") do |name|
  event_fund.update_columns(name:)
end

Given("the job queue is unavailable") do
  Thread.current[:integrations_queue_down] = true
end

After("@integration_stubs") do
  Thread.current[:integrations_queue_down] = nil
end

# ── Business actions ──────────────────────────────────────────────────────────────────────────────

When("Raj approves the call") do
  approve(event_call)
end

When("Raj approves the distribution") do
  approve(@event_distribution)
end

When("Raj edits the call's notes") do
  event_call.reload.update_columns(notes: "edited") # an approved call saved again
  event_call.reload.tap { |call| call.notes = "edited again" }.save!(validate: false)
end

When("Raj approves the call in a transaction that rolls back") do
  ActiveRecord::Base.transaction(requires_new: true) do
    approve(event_call)
    raise ActiveRecord::Rollback
  end
end

When("Raj approves the call and edits it in one transaction") do
  ActiveRecord::Base.transaction(requires_new: true) do
    approve(event_call)
    event_call.notes = "after approval"
    event_call.save!(validate: false)
  end
end

When("Rhea's remittance becomes Paid") do
  remittance = rhea_remittance
  remittance.status = "Paid"
  remittance.collected_amount_cents = remittance.call_amount_cents
  remittance.save!(validate: false)
end

When("Rhea's payment is reversed") do
  remittance = rhea_remittance
  remittance.status = "Pending"
  remittance.collected_amount_cents = 0
  remittance.save!(validate: false)
end

When("the integrations sweep runs") do
  IntegrationSweepJob.perform_now
end

When("the integrations sweep runs twice") do
  2.times { IntegrationSweepJob.perform_now }
end

When("the job queue is back and the sweep runs {int} minutes later") do |minutes|
  Thread.current[:integrations_queue_down] = nil
  travel(minutes.minutes) { IntegrationSweepJob.perform_now }
end

# ── Events tab ────────────────────────────────────────────────────────────────────────────────────

When("I open the Events tab of {string}") do |name|
  visit events_integration_connection_path(connection_named(name))
end

Then("I see {int} events, all off") do |count|
  boxes = page.all("#integration_events_form input[type=checkbox]")
  expect(boxes.size).to eq(count)
  expect(boxes.none?(&:checked?)).to be(true)
end

When("I switch on the events {string} and save") do |keys|
  keys.split(",").map(&:strip).each { |key| check "integration_event_#{key.tr('.', '_')}" }
  click_button "integration_events_save"
end

Then("{string} is subscribed to {string}") do |name, keys|
  expect(connection_named(name).subscribed_events_list).to match_array(keys.split(",").map(&:strip))
end

When("I save the events {string} for {string}") do |keys, name|
  rack_browser.patch integration_connection_path(connection_named(name)),
                     integration_connection: { subscribed_events: keys.split(",").map(&:strip) }
end

# ── Activity ──────────────────────────────────────────────────────────────────────────────────────

Then("{string} has {int} {string} entry/entries {string}") do |name, count, event_label, result|
  runs = runs_for(name, event_label)
  expect(runs.size).to eq(count)
  expect(runs.map(&:display_status).uniq).to eq([result])
end

Then("{string} has {int} {string} entry {string} with detail {string}") do |name, count, event_label, result, detail|
  runs = runs_for(name, event_label)
  expect(runs.size).to eq(count)
  expect(runs.map { |run| [run.display_status, run.error_message] }.uniq).to eq([[result, detail]])
end

Then("{string} has {int} {string} entry {string} after {int} attempts") do |name, count, event_label, result, attempts|
  runs = runs_for(name, event_label)
  expect(runs.size).to eq(count)
  expect(runs.map { |run| [run.display_status, run.attempts] }.uniq).to eq([[result, attempts]])
end

Then("{string} has no activity") do |name|
  expect(connection_named(name).integration_sync_runs).to be_none
end

Given("the connection has {int} activity entries, the newest at {string}") do |count, time|
  newest = Time.zone.parse("#{Time.zone.today} #{time}")
  rows = Array.new(count) do |i|
    at = newest - (count - 1 - i).minutes
    { entity_id: @connection.entity_id, integration_connection_id: @connection.id, kind: "test_message", trigger: "manual",
      status: "succeeded", attempts: 1, queued_at: at, started_at: at, finished_at: at, created_at: at, updated_at: at }
  end
  IntegrationSyncRun.insert_all!(rows)
  @newest_activity_at = newest
end

When("I open the Activity tab of {string}") do |name|
  visit activity_integration_connection_path(connection_named(name))
end

Then("I see {int} activity rows, the first at {string}") do |count, _time|
  rows = page.all("#integration_activity tbody tr")
  expect(rows.size).to eq(count)
  expect(rows.first.text).to include(I18n.l(@newest_activity_at))
end

Then("the activity columns are {string}") do |labels|
  expect(page.all("#integration_activity thead th").map(&:text)).to eq(labels.split(",").map(&:strip))
end

When("I open the next activity page") do
  click_link "integration_activity_older"
end

Then("I see {int} activity rows") do |count|
  expect(page.all("#integration_activity tbody tr").size).to eq(count)
end

Given("a {string} delivery has been Queued for {int} minutes") do |event, minutes|
  @run = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "event_delivery",
                                    trigger: "event", event_name: event, status: "queued", queued_at: minutes.minutes.ago,
                                    payload: sample_payload(event))
  @connection.update_columns(subscribed_events: [event])
end

Given("a {string} delivery is Queued") do |event|
  step %(a "#{event}" delivery has been Queued for 0 minutes)
end

When("the delivery runs") do
  IntegrationDeliveryJob.perform_now(@run.id)
end

Then("that delivery is {string}") do |result|
  expect(@run.reload.display_status).to eq(result)
end

def sample_payload(event)
  { "event" => event, "fund" => { "id" => 1, "name" => "Alpha Growth Fund I", "currency" => "INR" },
    "subject" => { "type" => "CapitalCall", "id" => 1, "name" => "Q3 2026 Drawdown" }, "trigger" => { "type" => "CapitalCall", "id" => 1 },
    "figures" => { "call_amount_cents" => "25000000000", "due_date" => "2026-12-15" }, "url" => "http://localhost:3000/capital_calls/1" }
end

# ── Slack messages ────────────────────────────────────────────────────────────────────────────────

Then("Slack received the text {string}") do |text|
  expect(posted_messages.pluck("text")).to include(text)
end

Then("Slack received a text ending {string}") do |ending|
  expect(last_message["text"]).to end_with(ending)
end

Then("Slack received a text not mentioning {string}") do |name|
  expect(last_message["text"]).not_to include(name)
end

Then("Slack received a fallback text containing {string}") do |text|
  expect(last_message["text"]).to include(text)
end

Then("the message has {string} and {string} in bold") do |first, second|
  bold = text_elements(last_message).select { |el| el.dig("style", "bold") }.pluck("text")
  expect(bold).to include(first, second)
end

Then("the message links {string} to the call") do |label|
  link = text_elements(last_message).find { |el| el["type"] == "link" }
  expect(link["text"]).to eq(label)
  expect(link["url"]).to end_with("/capital_calls/#{event_call.id}")
end

Then("the message has the literal text element {string}") do |text|
  expect(text_elements(last_message).pluck("text")).to include(text)
end

Then("Slack accepted the message once") do
  expect(posted_messages.size).to be <= 2 # a 429 answer, then the one accepted delivery
  expect(IntegrationSyncRun.where(status: "succeeded", kind: "event_delivery").count).to eq(1)
end

Then("no message was posted to Slack") do
  expect(a_request(:post, IntegrationsEventsSteps::WEBHOOK)).not_to have_been_made
end

Then("the stored payload does not mention {string}") do |text|
  expect(IntegrationSyncRun.where(kind: "event_delivery").pluck(:payload).to_json).not_to include(text)
end

Then("the stored payload and the Slack message mention {string}, {string} and {string}") do |a, b, c|
  payload = IntegrationSyncRun.where(kind: "event_delivery").last.payload.to_json
  text = last_message["text"]
  [a, b].each do |s|
    expect(payload).to include(s)
    expect(text).to include(s)
  end

  expect(text).to include(c)
  expect(payload).to include('"paid_count":14', '"total_count":20')
end

Then("neither mentions {string} nor {string}") do |name, amount|
  blob = IntegrationSyncRun.where(kind: "event_delivery").pluck(:payload).to_json + posted_messages.to_json
  expect(blob).not_to include(name)
  expect(blob).not_to include(amount)
end

Then("the call is approved") do
  expect(event_call.reload.approved).to be(true)
end

When("I post a test message for {string} directly") do |name|
  rack_browser.post test_message_integration_connection_path(connection_named(name))
end

Then("the connection {string} is {string} with its first failure time set") do |name, status|
  connection = connection_named(name)
  expect(connection.status).to eq(status)
  expect(connection.first_failed_at).to be_present
end

Then("{string} gets {int} {string} alert(s)") do |first_name, count, kind|
  user = User.find_by!(first_name:)
  alerts = alerts_for(@connection, kind).sum { |event| event.notifications.where(recipient: user).count }
  expect(alerts).to eq(count)
end

# ── Investor details ──────────────────────────────────────────────────────────────────────────────

Then("the investor details confirmation reads {string}") do |text|
  expect(find("#integration_investor_details_warning", visible: :all).text(:all).squish).to eq(text)
end

When("I confirm including investor details") do
  click_button "integration_investor_details_confirm", visible: :all
end

Then("the Events tab shows investor details {string}") do |text|
  visit events_integration_connection_path(@connection)
  expect(find("#integration_investor_details_state").text).to include(text)
end

When("I switch investor details off") do
  visit events_integration_connection_path(@connection)
  click_button "integration_investor_details_off", visible: :all
end

When("CapHive support signed in as me switches investor details on for {string}") do |name|
  @support_session = impersonation_session_for(@user)
  @support_session.patch investor_details_integration_connection_path(connection_named(name), include_investor_details: 1)
  @support_session.follow_redirect! while @support_session.response.redirect?
end

Then("investor details are off for {string}") do |name|
  expect(connection_named(name).settings_hash["include_investor_details"]).not_to be(true)
end

Then("the investor details switch is disabled for support on {string}") do |name|
  @support_session.get events_integration_connection_path(connection_named(name))
  toggle = Nokogiri::HTML(@support_session.response.body).at_css("#integration_investor_details_toggle")
  expect(toggle["disabled"]).not_to be_nil
end
