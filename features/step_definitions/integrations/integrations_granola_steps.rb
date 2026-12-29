# frozen_string_literal: true

# Granola (openspec/changes/granola-notes-sync/business-rules.md). Reused: integrations_steps.rb (pages, connections,
# disconnect, security events), integrations_entitlements_steps.rb (per-firm switch, "I am sent back with"),
# integrations_simulated_systems_steps.rb. Real connections talk to a WebMock stub of Granola's list call.

module IntegrationsGranolaSteps
  GRANOLA_NOTES = %r{\Ahttps://public-api\.granola\.ai/v1/notes(\?.*)?\z}

  def stub_granola_key(key, status:, body:)
    stub_request(:get, GRANOLA_NOTES).with(headers: { "Authorization" => "Bearer #{key}" })
                                     .to_return(status:, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end

  def granola_connections
    IntegrationConnection.where(entity_id: integration_entity.id, provider: "granola")
  end

  # A connection as the form would create it, without the check
  def create_granola_connection(runs:, status: "connected")
    provider = GranolaProvider.new
    entity = integration_entity
    connection = IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:,
                                                          grant: provider.send(:grant_for, "grn_live_alpha_old1"), user: @user)
    connection.update_columns(status:)
    runs.times do |i|
      IntegrationSyncRun.create!(entity_id: entity.id, integration_connection: connection, kind: "pass", trigger: "schedule",
                                 status: "succeeded", queued_at: (i + 1).hours.ago)
    end
    @granola_earlier_runs = connection.integration_sync_runs.ids
    connection
  end
end
World(IntegrationsGranolaSteps)

# The shared setup of business-rules.md: Alpha Capital with Priya (company admin) and Raj (a partner who can open Acme
# Pension, Acme Co-invest SPV and Bluewater FO), their investors, and Beta Partners. Granola is the simulated one, so
# meetings are records of its simulator and syncs run the real connector.
module GranolaWorld
  WEB = "https://notes.granola.ai/d/"

  def gr = @gr ||= {}

  def gr_firm(name)
    gr[name] ||= FactoryBot.create(:entity, name:, entity_type: "Investment Fund").tap do |entity|
      %i[enable_investors enable_kycs enable_funds enable_documents enable_integrations].each { |flag| entity.permissions.set(flag) }
      entity.enabled_integrations.set(:granola)
      entity.save!(validate: false)
      entity.create_entity_setting! unless entity.entity_setting
    end
  end

  def gr_user(first, last, email, firm, roles)
    gr[first] ||= FactoryBot.create(:user, entity: firm, first_name: first, last_name: last, email:).tap do |user|
      roles.each { |role| user.add_role(role) }
      user.reload
    end
  end

  def gr_investor(name, primary_email, contact: nil, firm: gr_firm("Alpha Capital"))
    gr[name] ||= FactoryBot.create(:investor, entity: firm, investor_name: name, primary_email:, category: "LP",
                                              investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family", primary_email:))
    gr_contact(name, *contact) if contact
    gr[name]
  end

  # contact: first name, last name, email
  def gr_contact(investor_name, first, last, email)
    investor = gr.fetch(investor_name)
    user = gr_user(first, last, email, investor.investor_entity, %i[investor])
    gr["access #{email}"] = FactoryBot.create(:investor_access, entity: investor.entity, investor:, user:, email:, first_name: first,
                                                                last_name: last, approved: true)
  end

  def gr_can_open(first, *investors)
    investors.each do |name|
      AccessRight.create!(entity: gr[name].entity, owner: gr[name], user_id: gr[first].id, notify: false, permissions: [:read])
    end
    gr[first].reload
  end

  def gr_setup
    return if gr["Olivia"]

    travel_to Time.zone.local(2026, 9, 30, 10)
    alpha = gr_firm("Alpha Capital")
    gr_user("Priya", "Nair", "priya@alphacap.com", alpha, %i[employee company_admin])
    gr_user("Raj", "Menon", "raj@alphacap.com", alpha, %i[employee])
    gr_investor("Acme Pension", "office@acmepension.com", contact: ["Jane", "Doe", "jane@acmepension.com"])
    gr_investor("Acme Co-invest SPV", "spv@acmecoinvest.com", contact: ["Mark", "Lee", "mark@acmepension.com"])
    gr_investor("Bluewater FO", "info@bluewater.co", contact: ["Ann", "Roy", "ann@bluewater.co"])
    gr_can_open("Raj", "Acme Pension", "Acme Co-invest SPV", "Bluewater FO")
    gr_user("Olivia", "Hart", "olivia@beta.com", gr_firm("Beta Partners"), %i[employee company_admin])
  end

  # Connected without a first read, so each scenario says what the simulated Granola holds before it is read
  def gr_connect(owner: gr_firm("Alpha Capital"), user: gr["Priya"])
    provider = GranolaProvider.new
    entity = gr_firm("Alpha Capital")
    grant = owner == entity ? provider.simulated_form_grant(entity).first : provider.send(:grant_for, "grn_sim_personal_1", simulated: true, owner:)
    connection = IntegrationConnection.create_from_grant!(entity:, owner:, provider:, grant:, user:)
    connection.integration_simulated_records.delete_all
    connection
  end

  def gr_connect_for_beta
    beta = gr["Beta Partners"]
    grant = GranolaProvider.new.simulated_form_grant(beta).first
    IntegrationConnection.create_from_grant!(entity: beta, owner: beta, provider: GranolaProvider.new, grant:, user: gr["Olivia"])
  end

  def gr_meeting_id(title) = "not_#{Digest::SHA256.hexdigest(title).first(14)}"

  # A meeting in the simulated Granola of every live connection (each key can read it), new or changed
  def gr_meeting(title, attendees:, owner: "raj@alphacap.com", summary: "- Discussed the fund", at: Time.zone.local(2026, 9, 28, 11), created: at, **more)
    gr["meeting #{title}"] = { title:, attendees:, owner:, summary:, at:, created:, **more }
    gr_connections.each { |connection| gr_write_meeting(connection, title) }
  end

  def gr_write_meeting(connection, title)
    m = gr.fetch("meeting #{title}")
    owner = User.find_by(email: m[:owner])
    fields = { "Title" => title, "OwnerName" => owner&.full_name, "OwnerEmail" => m[:owner], "MeetingAt" => m[:at].utc.iso8601,
               "CreatedAt" => m[:created].utc.iso8601, "UpdatedAt" => (m[:updated] || m[:created]).utc.iso8601,
               "Attendees" => Array(m[:attendees]).join(", "), "Summary" => m[:summary], "PrivateNotes" => m[:private_notes] }.compact
    record = connection.integration_simulated_records.live.find_by(external_id: gr_meeting_id(title))
    return record.update_fields!(fields, user: nil) if record

    IntegrationSimulatedRecord.write!(connection, "Note", fields, origin: "mock", external_id: gr_meeting_id(title))
  end

  def gr_connections = IntegrationConnection.where(entity_id: gr["Alpha Capital"].id, provider: "granola").not_disconnected.order(:id).to_a

  # Changed in Granola a minute later than now, so it is after the last read point
  def gr_change(title, **changes)
    travel 20.minutes
    gr_meeting(title, **gr.fetch("meeting #{title}").except(:title), **changes, updated: Time.current)
  end

  def gr_sync(connection = gr_connections.first)
    IntegrationPassJob.perform_now(connection.id, "schedule")
    @connection = connection.reload
    @last_run = connection.integration_sync_runs.order(:id).last
  end

  def gr_item(title) = IntegrationReviewItem.where(entity_id: gr["Alpha Capital"].id, external_id: gr_meeting_id(title)).sole
  def gr_notes(name = nil) = Note.where(entity_id: gr["Alpha Capital"].id).then { |notes| name ? notes.where(owner: gr.fetch(name)) : notes }

  # Granola's answers to "get one meeting", from the simulator's call log
  def gr_fetches(title) = IntegrationSimulatedApiCall.where(entity_id: gr["Alpha Capital"].id).where("url LIKE ?", "%#{gr_meeting_id(title)}%").count

  # A real browser drops a login cookie that expired by its own clock, so it signs in at the real time
  def gr_sign_in(first)
    travel_back unless Capybara.current_driver == :rack_test
    Capybara.reset_sessions!
    log_in(gr.fetch(first))
  end
end
World(GranolaWorld)

After("@granola") { travel_back }

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("Granola accepts the key {string}") do |key|
  stub_granola_key(key, status: 200, body: { notes: [], hasMore: false, cursor: nil })
end

Given("Granola rejects the key {string}") do |key|
  stub_granola_key(key, status: 401, body: { code: "INVALID_API_KEY", message: "Invalid API key" })
end

Given("my entity has a Granola connection with {int} activity entries") do |count|
  @connection = create_granola_connection(runs: count)
end

Given("my entity has a Granola connection that needs reconnecting with {int} activity entries") do |count|
  @connection = create_granola_connection(runs: count, status: "needs_reconnect")
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

When("I open the Granola form") { visit new_granola_connection_path }

When("I paste the Granola key {string}") do |key|
  fill_in "granola_api_key", with: key
  click_button "granola_submit"
end

When("I click Reconnect and paste the Granola key {string}") do |key|
  click_button "Reconnect", match: :first
  fill_in "granola_api_key", with: key
  click_button "granola_submit"
end

When("I disconnect the Granola connection") do
  @connection = granola_connections.last
  visit integration_connection_path(@connection)
  step "I disconnect the connection"
end

When("I post the Granola key {string} directly") do |key|
  page.driver.submit :post, granola_connections_path, { api_key: key }
end

When("CapHive support signed in as me posts the Granola key {string}") do |key|
  @support_session = impersonation_session_for(@user)
  @support_session.post granola_connections_path, params: { api_key: key }
  @support_session.follow_redirect! while @support_session.response.redirect?
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

# The inline test adapter runs the pass at once; its Activity entry shows it was started by the person who connected
Then("Granola's first sync was queued") do
  runs = granola_connections.last.integration_sync_runs
  expect(runs.pluck(:kind, :trigger, :created_by_id)).to eq([["pass", "manual", @user.id]])
end

Then("the Granola key is stored only in the encrypted credentials") do
  connection = granola_connections.last
  key = "grn_live_alpha_1a2b"
  expect(connection.credentials_hash).to eq("api_key" => key)
  raw = IntegrationConnection.connection.select_one("SELECT * FROM integration_connections WHERE id = #{connection.id}")
  expect(raw.values.join(" ")).not_to include(key)
  expect(connection.audits.map { |a| a.audited_changes.to_s }.join).not_to include(key)
end

Then("the Integrations page lists the connection {string}") do |name|
  connection = IntegrationConnection.find_by!(entity_id: integration_entity.id, name:)
  visit integration_connections_path
  expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(connection)}", visible: :all)
end

Then("the same Granola connection is connected with its {int} earlier activity entries") do |count|
  expect(granola_connections.pluck(:id, :status)).to eq([[@connection.id, "connected"]])
  expect(@granola_earlier_runs.size).to eq(count)
  expect(@connection.integration_sync_runs.ids).to include(*@granola_earlier_runs)
end

Then("my entity has {int} Granola connection(s)") { |count| expect(granola_connections.count).to eq(count) }

Then("no request was made to Granola") do
  expect(a_request(:any, /granola\.ai/)).not_to have_been_made
end

Then("every request to Granola was a read") do
  expect(a_request(:get, /granola\.ai/)).to have_been_made.at_least_once
  %i[post put patch delete].each { |verb| expect(a_request(verb, /granola\.ai/)).not_to have_been_made }
end

# ── Shared setup (GranolaWorld) ───────────────────────────────────────────────────────────────────

Given("Alpha Capital has Granola connected") do
  gr_setup
  @connection = gr_connect
end

Given("Alpha Capital can use Granola") { gr_setup }

Given("Granola has the meeting {string} with {string} saying {string}") do |title, attendees, summary|
  gr_meeting(title, attendees: attendees.split(", "), summary:)
end

Given("Granola has the meeting {string} with {string}") { |title, attendees| gr_meeting(title, attendees: attendees.split(", ")) }

Given("Granola has the meeting {string} of {string} with {string}") do |title, date, attendees|
  gr_meeting(title, attendees: attendees.split(", "), at: Time.zone.parse(date) + 11.hours)
end

Given("Granola has the meeting {string} owned by {string} with {string}") do |title, owner, attendees|
  gr_meeting(title, owner:, attendees: attendees.split(", "))
end

Given("an investor {string} has the primary email {string}") { |name, email| gr_investor(name, email) }

Given("the last interaction with {string} was {string}") do |name, date|
  gr[name].update_columns(last_interaction_date: Date.strptime(date, "%d/%m/%Y"))
end

Given("{string} can't open {string}") do |first, name|
  AccessRight.where(owner: gr[name], user_id: gr[first].id).find_each(&:destroy)
  gr[first].reload
end

Given("the meeting {string} was made on {string} and edited today") do |title, date|
  gr_meeting(title, attendees: ["jane@acmepension.com"], at: Time.zone.parse(date) + 11.hours, updated: Time.current)
end

Given("Granola has {int} meetings with Jane and a sync reads at most {int}") do |count, limit|
  count.times { |i| gr_meeting("Catch-up #{i + 1}", attendees: ["jane@acmepension.com"], at: Time.zone.local(2026, 9, 20 + i, 11)) }
  stub_const("GranolaSync::MAX_FETCHES", limit)
end

# ── Syncing ───────────────────────────────────────────────────────────────────────────────────────

When("Granola syncs") { gr_sync }

When("Granola syncs {int} times") do |count|
  count.times do
    gr_sync
    travel 15.minutes
  end
end

When("Granola syncs again {int} minutes later") do |minutes|
  travel minutes.minutes
  gr_sync
end

When("Priya disconnects Granola and connects it again") do
  gr_sign_in("Priya")
  visit integration_connection_path(gr_connections.first)
  @connection = gr_connections.first
  step "I disconnect the connection"
  travel 1.hour
  @connection = gr_connect
  gr.keys.grep(/\Ameeting /).each { |key| gr_write_meeting(@connection, key.delete_prefix("meeting ")) }
end

When("saving a note fails once while Granola syncs, for the meeting {string}") do |title|
  # A fault while that meeting's note is written: it must not leave a row behind, nor stop the other meeting
  fault = Module.new do
    define_method(:html) { @payload["title"] == title && GranolaWorld.fail_once.delete(title) ? raise("disk full") : super() }
  end
  GranolaWorld.fail_once << title
  GranolaNoteContent.prepend(fault)
  gr_sync
end

def GranolaWorld.fail_once = @fail_once ||= []

# ── What was filed ────────────────────────────────────────────────────────────────────────────────

Then("{string} has {int} imported note(s)") { |name, count| expect(gr_notes(name).count).to eq(count) }
Then("no note was imported") { expect(gr_notes.count).to eq(0) }

Then("the note on {string} is by {string}, dated {string}, with {string}, tagged {string}") do |name, author, date, contact, tag|
  note = gr_notes(name).sole
  expect([note.user.full_name, I18n.l(note.on, format: "%d/%m/%Y"), note.touch_point&.full_name, note.tags]).to eq([author, date, contact, tag])
end

Then("the note on {string} says {string}") { |name, text| expect(gr_notes(name).sole.details.to_plain_text).to include(text) }
Then("the note on {string} doesn't say {string}") { |name, text| expect(gr_notes(name).sole.details.to_plain_text).not_to include(text) }

Then("the note on {string} links to the meeting {string} in Granola") do |name, title|
  expect(gr_notes(name).sole.details.to_s).to include(%(href="#{GranolaWorld::WEB}#{gr_meeting_id(title)}"))
end

Then("{string} sees the note on the {string} page with {string}") do |first, name, text|
  gr_sign_in(first)
  visit note_path(gr_notes(name).sole)
  expect(page).to have_text(text)
end

Then("the last interaction with {string} is {string}") do |name, date|
  expect(I18n.l(gr[name].reload.last_interaction_date, format: "%d/%m/%Y")).to eq(date)
end

Then("the last sync read {int}, wrote {int} and skipped {int}") do |read, written, skipped|
  expect([@last_run.status, @last_run.read_count, @last_run.written_count, @last_run.skipped_count]).to eq(["succeeded", read, written, skipped])
end

Then("the last sync {string} with {string}") do |status, text|
  expect(@last_run.status).to eq(status)
  expect(@last_run.error_message.to_s).to include(text)
end

Then("reading a meeting takes at most {int} queries") do |budget|
  counts = []
  import = GranolaMeetingImport.instance_method(:call)
  allow_any_instance_of(GranolaMeetingImport).to receive(:call) do |instance, payload|
    queries = 0
    counter = ->(*, event) { queries += 1 unless event[:name].in?(%w[SCHEMA TRANSACTION]) || event[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { import.bind_call(instance, payload) }.tap { counts << queries }
  end
  gr_sync
  puts "queries per meeting: #{counts.inspect}"
  expect(counts.max).to be <= budget
end

Then("the meeting {string} was fetched {int} time(s)") { |title, count| expect(gr_fetches(title)).to eq(count) }

Then("the meeting {string} is {string}") do |title, status|
  words = { "Filed" => "accepted", "To review" => "pending", "Ignored" => "ignored", "Discarded" => "dismissed" }
  expect(gr_item(title).status).to eq(words.fetch(status))
end

Then("the meeting {string} is to review because {string}") do |title, reason|
  expect([gr_item(title).status, gr_item(title).fields["reason"]]).to eq(["pending", reason])
end

Then("nothing of the summary {string} is kept for {string}") do |summary, title|
  expect(gr_item(title).attributes.to_json).not_to include(summary)
end

Then("the meeting {string} isn't held") do |title|
  expect(IntegrationReviewItem.where(external_id: gr_meeting_id(title))).to be_none
end

Then("{int} meetings are held, each with one note") do |count|
  expect([IntegrationReviewItem.where(entity_id: gr["Alpha Capital"].id).count, gr_notes.count]).to eq([count, count])
  expect(IntegrationRecordLink.where(entity_id: gr["Alpha Capital"].id).distinct.count(:external_id)).to eq(count)
end

Then("the note on {string} has no script and no unsafe link") do |name|
  html = Nokogiri::HTML5.fragment(gr_notes(name).sole.details.to_s)
  expect(html.css("script, img")).to be_empty
  expect(html.css("a").map { |a| a["href"] }.reject { |href| href.start_with?("https://") }).to eq([])
end

# ── Granola Meetings: the page and the Meetings tab ───────────────────────────────────────────────

When("{word} opens Granola Meetings") do |first|
  gr_sign_in(first)
  visit granola_meetings_path
end

When("{word} opens Granola Meetings from the Stakeholders menu") do |first|
  gr_sign_in(first)
  visit investors_path
  link = find("a.sidebar-link[href='/integrations/granola/meetings']", visible: :all)
  page.execute_script("arguments[0].click()", link)
  expect(page).to have_css("h1", text: "Granola Meetings")
end

When("{word} opens the Meetings tab of the Granola connection in Integrations") do |first|
  gr_sign_in(first)
  visit integration_connections_path
  click_link "Connections", match: :first
  within("##{ActionView::RecordIdentifier.dom_id(@connection)}") { first("a").click }
  click_link "Meetings", id: "connection_tab_meetings"
end

When("they open the {string} tab") { |label| click_link label, id: "granola_tab_#{{ 'To review' => 'pending', 'Filed' => 'accepted', 'Ignored' => 'ignored', 'Discarded' => 'dismissed' }.fetch(label)}" }

Then("the row {string} says {string} and suggests {string}") do |title, reason, investors|
  within(find("tr", text: title)) do
    expect(page).to have_text(reason)
    investors.split(", ").each { |name| expect(page).to have_field(name) }
  end
end

When("they tick {string} for {string} and click File") do |investors, title|
  within(find("tr", text: title)) do
    investors.split(", ").each { |name| check name }
    click_button "File"
  end
end

When("they untick everything for {string} and click File") do |title|
  within(find("tr", text: title)) do
    all("input[type=checkbox]").each { |box| box.set(false) }
    click_button "File"
  end
end

When("they choose {string} in the File popup for {string}") do |name, title|
  within(find("tr", text: title)) { click_link "Choose…" }
  within(".frame-popup") do
    find(".select2-selection").click
  end
  find(".select2-results__option", text: name).click
  click_button "granola_file_submit"
end

When("they click {string} for {string}") { |button, title| within(find("tr", text: title)) { click_button button } }

Then("the list no longer shows {string}") { |title| expect(page).to have_no_css("#granola_meetings_list tr", text: title) }
Then("they see the meeting {string}") { |title| expect(page).to have_css("#granola_meetings_list tr", text: title) }
Then("they are told {string}") { |text| expect(page).to have_text(text) }

Then("the counts are {int} to review, {int} filed, {int} ignored and {int} discarded") do |*counts|
  expect(%w[pending accepted ignored dismissed].map { |key| find("#granola_tab_#{key} .badge").text.to_i }).to eq(counts)
end

Then("the meeting {string} was filed by {string}") { |title, first| expect(gr_item(title).reviewed_by).to eq(gr.fetch(first)) }

Given("{string} {string} is added to {string} as an approved contact with {string}") do |first, last, investor, email|
  gr_contact(investor, first, last, email)
end

When("{string} is removed from the meeting {string} in Granola") do |email, title|
  gr_change(title, attendees: gr.fetch("meeting #{title}")[:attendees] - [email])
end

When("the meeting {string} changes to {string} in Granola") { |title, summary| gr_change(title, summary:) }

Given("Granola was disconnected") do
  gr_connections.first.disconnect!(gr["Priya"])
  gr_sign_in("Priya")
  visit granola_meetings_path(status: "ignored")
end

When("Priya files {string} on Beta's investor directly") do |title|
  foreign = gr_investor("Beta LP", "lp@betalp.com", firm: gr_firm("Beta Partners"))
  gr_sign_in("Priya")
  page.driver.submit :post, file_granola_meeting_path(gr_item(title)), { investor_ids: [foreign.id, gr["Acme Pension"].id] }
end

When("Olivia files {string} by its id") do |title|
  gr_sign_in("Olivia")
  gr_connect_for_beta
  page.driver.submit :post, file_granola_meeting_path(gr_item(title)), { investor_ids: [gr["Acme Pension"].id] }
end

# CapHive answers a record you can't reach, or an action you may not take, by sending you to the home page
Then("they are turned away") { expect(page).to have_current_path("/", ignore_query: true) }

Given("{int} meetings wait for review, and one is filed") do |count|
  count.times { |i| gr_meeting("Joint call #{i + 1}", attendees: ["jane@acmepension.com", "mark@acmepension.com"]) }
  gr_meeting("Q3 check-in", attendees: ["jane@acmepension.com"])
  gr_sync
end

Then("Priya's {string} list runs the same number of queries for {int} more meetings, at most {int}") do |label, more, budget|
  gr_sign_in("Priya")
  status = GranolaMeetingsHelper::GRANOLA_STATUSES.find { |_key, (text)| text == label }.first
  count = lambda do
    visit granola_meetings_path(status:)
    queries = []
    counter = ->(*, event) { queries << event[:sql] unless event[:name].in?(%w[SCHEMA TRANSACTION]) || event[:cached] }
    # The list itself: what the frame loads, without the layout around it
    page.driver.header "Turbo-Frame", "granola_meetings"
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { visit granola_meetings_path(status:) }
    page.driver.header "Turbo-Frame", nil
    queries.size
  end
  before = count.call
  more.times { |i| gr_meeting("Later call #{i + 1}", attendees: label == "Filed" ? ["ann@bluewater.co"] : ["jane@acmepension.com", "mark@acmepension.com"]) }
  gr_sync
  after = count.call
  puts "queries for #{label}: #{before} then #{after}"
  expect(after).to eq(before)
  expect(after).to be <= budget
end

# ── Updates and health ────────────────────────────────────────────────────────────────────────────

When("Priya adds {string} to the note on {string}") do |text, name|
  note = gr_notes(name).sole
  gr_sign_in("Priya")
  visit edit_note_path(note)
  field = find("input[name='note[details]']", visible: :all)
  field.set("#{field.value}<p>#{text}</p>")
  find("form[action='#{note_path(note)}'] [type=submit]").click
  expect(gr_notes(name).sole.details.to_plain_text).to include(text)
end

When("Priya deletes the note on {string}") do |name|
  gr_sign_in("Priya")
  page.driver.submit :delete, note_path(gr_notes(name).sole), {}
  expect(gr_notes(name)).to be_none
end

Given("Granola answers {string} from now on") { |fault| IntegrationSimulatorFault.set!(gr_connections.first, kind: fault, scope: "every") }

Given("the workspace's Granola subscription lapses") do
  gr_connections.first.update!(credentials: { "api_key" => "grn_lapsed_workspace" }.to_json)
end

When("Priya reconnects Granola with a valid key") do
  IntegrationSimulatorFault.clear!(gr_connections.first)
  gr_sign_in("Priya")
  visit integration_connection_path(gr_connections.first)
  click_button "Reconnect", match: :first
  fill_in "granola_api_key", with: "grn_new_workspace_9z8y"
  click_button "granola_submit"
  expect(page).to have_text("Granola reconnected")
  @last_run = gr_connections.first.integration_sync_runs.order(:id).last
end

Then("the Granola connection is {string}") { |status| expect(gr_connections.first.status).to eq(status) }

Then("{string} got {int} {string} alert(s) about Granola") do |first, count, kind|
  events = Noticed::Event.where(type: "IntegrationConnectionNotifier").select { |event| event.params[:kind].to_s == kind }
  expect(events.sum { |event| event.notifications.where(recipient: gr.fetch(first)).count }).to eq(count)
end

Then("Priya sees on the connection page {string}") do |text|
  gr_sign_in("Priya")
  visit integration_connection_path(gr_connections.first)
  expect(page).to have_text(text)
end

# ── A person's own Granola ────────────────────────────────────────────────────────────────────────

Given("Raj has connected Granola too") { @raj_connection = gr_connect_raj }

module GranolaWorld
  # Raj's own key reads the same meetings as the workspace's
  def gr_connect_raj
    connection = gr_connect(owner: gr["Raj"], user: gr["Raj"])
    gr.keys.grep(/\Ameeting /).each { |key| gr_write_meeting(connection, key.delete_prefix("meeting ")) }
    connection
  end
end

Given("Granola has Raj's meeting {string} with {string} and the private notes {string}") do |title, attendees, notes|
  gr_meeting(title, attendees: attendees.split(", "), private_notes: notes)
end

Given("only the workspace has the meeting {string} with {string}") do |title, attendees|
  gr["meeting #{title}"] = { title:, attendees: attendees.split(", "), owner: "priya@alphacap.com", summary: "- x",
                             at: Time.zone.local(2026, 9, 28, 11), created: Time.zone.local(2026, 9, 28, 11) }
  gr_write_meeting(@connection, title)
end

When("the workspace syncs") { gr_sync(gr_connections.find { |c| c.owner_type == "Entity" }) }
When("Raj's Granola syncs") { gr_sync(gr_connections.find { |c| c.owner_type == "User" }) }

When("Raj connects Granola from My profile with the key {string}") do |key|
  gr_sign_in("Raj")
  visit user_path(gr["Raj"])
  click_link "granola_profile_connect"
  expect(page).to have_css("#granola_privacy")
  fill_in "granola_api_key", with: key
  click_button "granola_submit"
end

Then("Raj's connection {string} belongs to Raj and is {string}") do |name, status|
  connection = IntegrationConnection.find_by!(name:)
  expect([connection.owner, connection.status, connection.settings_hash["key_last4"]]).to eq([gr["Raj"], status, "1a2b"])
  @raj_connection = connection
end

Then("Raj can sync, pause, resume and disconnect it from its page") do
  visit user_path(gr["Raj"])
  click_link "granola_profile_open"
  click_button "Sync now"
  expect(page).to have_text("Sync started")
  click_button "Pause"
  expect(@raj_connection.reload.status).to eq("paused")
  click_button "Resume"
  expect(@raj_connection.reload.status).to eq("connected")
  @connection = @raj_connection
  step "I disconnect the connection"
  expect(@raj_connection.reload.status).to eq("disconnected")
end

Then("{word} sees {int} meeting(s) to review") do |first, count|
  gr_sign_in(first)
  visit granola_meetings_path
  expect(all("#granola_meetings_table tbody tr").size).to eq(count)
end

Given("Raj's key is revoked") { IntegrationSimulatorFault.set!(@raj_connection, kind: "refused", scope: "every") }
Given("Raj has left the firm") { gr["Raj"].update_columns(active: false) }

Given("Raj's connection needs reconnecting") { @raj_connection.mark_needs_reconnect!("Granola rejected the API key") }

When("Priya posts a new key to Raj's connection") do
  gr_sign_in("Priya")
  @raj_credentials = @raj_connection.reload.credentials
  page.driver.submit :patch, granola_connection_path(@raj_connection), { api_key: "grn_from_priya_0000" }
end

Then("Raj's connection keeps his key") do
  expect([@raj_connection.reload.status, @raj_connection.credentials]).to eq(["needs_reconnect", @raj_credentials])
end

Given("Alpha Capital has a Slack connection") { @connection = create_slack_connection(gr["Alpha Capital"], channel: "#fund-ops") }

When("Raj opens the page {string}") do |path|
  gr_sign_in("Raj") unless @raj_signed_in
  @raj_signed_in = true
  visit path.gsub(":slack", @connection.id.to_s)
end

# ── Found in review: contacts who leave, corrected dates, a connection that ends ──────────────────

When("Priya disconnects Raj's connection") do
  gr_sign_in("Priya")
  @connection = @raj_connection
  visit integration_connection_path(@raj_connection)
  step "I disconnect the connection"
end

Then("Raj's connection is disconnected and his key is gone") do
  expect([@raj_connection.reload.status, @raj_connection.credentials]).to eq(["disconnected", nil])
end

Then("the meeting {string} belongs to the workspace and waits for review") do |title|
  item = gr_item(title)
  expect([item.integration_connection.owner_type, item.status]).to eq(%w[Entity pending])
end

Given("Jane is no longer a contact of {string}") do |name|
  InvestorAccess.where(investor: gr.fetch(name), email: "jane@acmepension.com").find_each(&:destroy!)
end

Then("the last sync {string} and moved the read point") do |status|
  expect(@last_run.status).to eq(status)
  expect(Time.iso8601(@connection.settings_hash["cursor_at"])).to be_within(3.minutes).of(Time.current)
end

Given("Priya corrected the date of the note on {string} to {string}") do |name, date|
  note = gr_notes(name).sole
  gr_sign_in("Priya")
  page.driver.submit :patch, note_path(note), { note: { on: Date.strptime(date, "%d/%m/%Y").iso8601 } }
  expect(I18n.l(note.reload.on, format: "%d/%m/%Y")).to eq(date)
end

Then("the note on {string} is dated {string}") do |name, date|
  expect(I18n.l(gr_notes(name).sole.on, format: "%d/%m/%Y")).to eq(date)
end

When("Granola answers a list with {string} and then syncs") do |body|
  @read_point = gr_connections.first.settings_hash["cursor_at"]
  travel 20.minutes
  answer = Struct.new(:status, :body, :headers).new(200, body, {})
  allow_any_instance_of(Faraday::Connection).to receive(:get).and_return(answer)
  gr_sync
end

Then("the read point has not moved") do
  expect(@read_point).to be_present
  expect(@connection.settings_hash["cursor_at"]).to eq(@read_point)
  expect(@last_run.status).not_to eq("succeeded")
end

When("Raj posts to the matches, mappings and review of his own connection") do
  base = "/integration_connections/#{@raj_connection.id}"
  @raj_answers = %w[matches/confirm matches/suggest field_mappings/reset account_mappings/confirm].map do |path|
    page.driver.submit :post, "#{base}/#{path}?page=1", {}
    [path, page.current_path, page.text]
  end
end

Then("each is refused and no investor name is shown") do
  expect(@raj_answers.map(&:second).uniq).to eq(["/"]), @raj_answers.map { |a| a.first(2) }.inspect
  expect(@raj_answers.map(&:third).join).not_to include("Acme Pension", "Bluewater FO")
end

When("the meeting {string} moves to {string} in Granola") do |title, date|
  gr_change(title, at: Time.zone.strptime(date, "%d/%m/%Y") + 11.hours)
end

When("Raj's new Granola connection syncs") { gr_sync(@raj_connection) }
Given("Raj's user was deleted") { gr["Raj"].destroy! }
