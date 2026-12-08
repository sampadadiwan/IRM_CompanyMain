# frozen_string_literal: true

# "Hide personal data from the AI" — features/ai/support_console/no_pii_*.feature.
# Records and ids: openspec/changes/support-console-no-pii/business-rules.md#shared-setup

# Inserted with their ids from the shared setup, so scenarios can name "KYC #501" as the screen does.
Given('{string} has the people of the worked examples') do |entity_name|
  entity = support_console_entity(entity_name)
  other = support_console_entity("Beta Capital")
  base = { entity_id: entity.id, created_at: Time.current, updated_at: Time.current }
  investor = ->(id, name, extra = {}) { Investor.insert!(base.merge(id: id, investor_name: name, investor_entity_id: entity.id, category: "LP").merge(extra)) }
  kyc = ->(id, investor_id, name, extra = {}) { InvestorKyc.insert!(base.merge(id: id, investor_id: investor_id, full_name: name).merge(extra)) }
  # One investor each, known by a single word, so only the KYC carries the person's name.
  own_investor = ->(id, extra = {}) { investor.call(id + 1091, "LP#{id}", extra) && (id + 1091) }

  investor.call(1368, "Anil Mehta", pan: "ABCPM1234K")
  kyc.call(501, 1368, "Anil Mehta", PAN: "ABCPM1234K", bank_account_number: "50100234567812")
  kyc.call(502, 1368, "Anil & Kavya Mehta", PAN: "ABCPM1234K")
  InvestorAccess.insert!(base.merge(id: 9021, investor_id: 1368, first_name: "Anil", last_name: "Mehta", email: "anil@gmail.com", phone: "98450 12345"))
  [610, 611].each { |id| kyc.call(id, own_investor.call(id), "Priya Nair") }
  (620..626).each { |id| kyc.call(id, own_investor.call(id), "Rahul Jain") }
  # E81 — one KYC, two names
  kyc.call(630, own_investor.call(630), "Asha Rao", investor_name: "Asha Rao HUF")
  # E69 — the sponsor invests in its own fund
  investor.call(1400, entity_name)
  kyc.call(880, own_investor.call(880, entity_id: other.id), "Sunil Kapoor", entity_id: other.id)
  User.insert!(base.merge(id: 344_344, first_name: "Rohan", last_name: "Shah", email: "rohan@goldenangels.in"))
end

# E82 — storing its first question failed
Given('{string} has a conversation about {string} without a question') do |first_name, entity_name|
  @running_session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: @support_console_users.fetch(first_name),
                                              chattable: support_console_entity(entity_name), channel: "web", status: "active")
end

When('I switch off hiding personal data') do
  uncheck "support-console-hide-pii"
end

Then('the switch to hide personal data is on') do
  expect(page).to have_checked_field("support-console-hide-pii")
end

Then('there is no switch to hide personal data') do
  expect(page).to have_no_field("support-console-hide-pii")
end

Then('the relay received the question {string} with personal data {string}') do |question, mode|
  signature = relay_turn_signatures.last
  body = JSON.parse(signature.body)
  expect(body["question"]).to eq(question)
  # Hidden questions go to a path an older machine does not have (X18).
  expect([body["hide_pii"], signature.uri.path]).to eq(mode == "hidden" ? [true, "/turns/hidden"] : [false, "/turns"])
end

Then('the relay never received {string}') do |text|
  relay_turn_signatures.each { |signature| expect(signature.body).not_to include(text) }
end

Then('the question says {string}') do |notice|
  expect(page).to have_css("[data-role='replacements']", text: notice)
end

Then('the question has no notice') do
  expect(page).to have_css(".aic-question")
  expect(page).to have_no_css("[data-role='replacements']")
end

Then('the header says {string} with the tooltip {string}') do |text, tooltip|
  expect(page).to have_css("span.badge[title*='#{tooltip}']", text: text)
end

Then('the answer shows the hidden-value badge {string}') do |text|
  expect(page).to have_css(".aic-answer-body span.badge", text: text, exact_text: true)
end

Then('the answer shows the hidden-value badge {string} in a table') do |text|
  expect(page).to have_css(".aic-answer-body td span.badge", text: text, exact_text: true)
end

Then('the answer shows no badge') do
  expect(page).to have_css(".aic-answer-body")
  expect(page).to have_no_css(".aic-answer-body span.badge")
end

Then('the link {string} is followed by the name {string}') do |link, name|
  expect(page).to have_css(".aic-answer-body a:contains('#{link}') + span", text: name)
end

Then('the link {string} has no name beside it') do |link|
  expect(page).to have_css(".aic-answer-body a", text: link)
  expect(page).to have_no_css(".aic-answer-body a + span")
end

# E56 — past the screen, as a forged request would
When('I post the follow-up {string} with hiding personal data off') do |question|
  session = AgentChatSession.order(:id).last
  page.driver.submit :post, support_console_turns_path(session.chattable), { session_id: session.id, question: question, hide_pii: "0" }
end

When('I post a first question about {string} with hiding personal data off') do |entity_name|
  page.driver.submit :post, support_console_turns_path(support_console_entity(entity_name)), { question: "Show everyone", hide_pii: "0" }
end

# X18 — a machine on the previous release knows /turns only
Given('the support machine still runs the previous release') do
  stub_relay_turns(SupportConsoleRelayStub.answer("Answered with personal data visible"))
  WebMock::API.stub_request(:post, "#{SupportConsoleRelayStub::URL}/turns/hidden").to_return(status: 404)
end

Then('the relay only got the hidden question') do
  expect(relay_turn_signatures.map { |signature| signature.uri.path }.uniq).to eq(["/turns/hidden"])
end

Given('cleaning the question fails') do
  allow(SupportConsoleQuestionCleaner).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "lost connection")
end

Given('looking up the linked names fails') do
  allow(SupportConsoleRecordNames).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "lost connection")
end

Given('{string} also has {int} more KYCs and {int} more users') do |entity_name, kycs, users|
  entity = support_console_entity(entity_name)
  base = { entity_id: entity.id, created_at: Time.current, updated_at: Time.current }
  InvestorKyc.insert_all!(Array.new(kycs) { |i| base.merge(investor_id: 1368, full_name: "Person Number#{i}") })
  User.insert_all!(Array.new(users) { |i| base.merge(first_name: "Staff", last_name: "Number#{i}", email: "staff#{i}@goldenangels.in") })
end

Then('cleaning {string} for {string} runs at most {int} database queries') do |question, entity_name, budget|
  entity = support_console_entity(entity_name)
  queries = 0
  counter = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { SupportConsoleQuestionCleaner.call(entity, question) }
  expect(queries).to be <= budget
end

Then('another chat screen shows {string} as plain text') do |text|
  html = ApplicationController.helpers.ai_answer_html(text, mode: :rich)
  expect(html).to include(text)
  expect(html).not_to include("badge")
end

Given('the relay looks up {string}, thinks, and answers {string}') do |table, text|
  events = [{ type: "progress", text: "Looking up #{table}" }, { type: "thinking" }, { type: "text", delta: text }, { type: "result", claude_session_id: "cs-1" }]
  stub_relay_turns(SupportConsoleRelayStub.ndjson(events))
end

# What an open page would have shown, from the updates the job sent.
Then('the live updates showed {string} and then {string}') do |first, second|
  shown = @live_updates.select { |update| update[:partial] == "support_console/message" && update[:locals][:metadata] }.map do |update|
    html = ApplicationController.render(partial: update[:partial], locals: update[:locals])
    Nokogiri::HTML5.fragment(html).at_css(".aic-pending")&.text&.squish
  end
  expect(shown.compact.first(2)).to eq([first, second])
end

# --- the published list and code (no_pii_rollout.feature) ---------------------------------------------------

# @return [Hash] the app's schema plus the given columns, resolved against the real list
def resolved_personal_fields(table: nil, column: nil, type: nil, list: SupportConsolePersonalFields.current)
  schema = Rails.root.join("db/schema.rb").read
  schema = schema.sub(/(create_table "#{table}".*?\n)/) { "#{Regexp.last_match(1)}    t.#{type} \"#{column}\"\n" } if table
  Tempfile.create("schema") do |file|
    file.write(schema)
    file.flush
    list.resolve(file.path)
  end
end

When('a release adds the {word} column {string} to {string}') do |type, column, table|
  @personal_fields = resolved_personal_fields(table: table, column: column, type: type)
end

When("the personal-fields list is built from the app's schema") do
  @personal_fields = resolved_personal_fields
end

When('the list is built with the extra entry {string}') do |entry|
  config = YAML.safe_load_file(SupportConsolePersonalFields::PATH)
  config["tables"][entry] = "personal:pan"
  Tempfile.create("list") do |file|
    file.write(config.to_yaml)
    file.flush
    @personal_fields = resolved_personal_fields(list: SupportConsolePersonalFields.new(file.path))
  end
end

Then('{string} is shown as {string}') do |field, treatment|
  table, column = field.split(".")
  expect(@personal_fields.dig("columns", table, column)).to eq(treatment == "stored" ? nil : treatment)
end

Then('{string} is reported as unlisted') do |field|
  expect(@personal_fields["unlisted"]).to eq([field])
end

Then('no column is reported as unlisted') do
  expect(@personal_fields["unlisted"]).to be_empty
end

# @return [Array<String>] columns scrubbed from development copies that the console would show as stored
def scrubbed_but_shown(columns)
  columns.flat_map { |table, names| names.keys.map { |name| [table, name.downcase] } }
         .reject { |table, name| @personal_fields.dig("columns", table, name).to_s.match?(/\A(personal|text:never|json:reply)/) }
         .map { |pair| pair.join(".") }
end

Then('every column scrubbed from development copies is hidden') do
  expect(scrubbed_but_shown(DevPiiScrubber::COLUMNS)).to be_empty
end

Then('scrubbing {string} as well would be reported') do |field|
  table, column = field.split(".")
  expect(scrubbed_but_shown(DevPiiScrubber::COLUMNS.merge(table => { column => :digits }))).to eq([field])
end

Then('a malformed list stops the archive') do
  Tempfile.create("list") do |file|
    file.write("personal: [unclosed")
    file.flush
    expect { SupportConsolePersonalFields.new(file.path) }.to raise_error(Psych::Exception)
  end
end

Then('the machine check of that archive says {string}') do |line|
  machine = Rails.root.join("support_console/machine")
  # No database here: only the lines about the code archive matter.
  output, = Open3.capture2e({ "SUPPORT_CONSOLE_CODE_DIR" => @archive_dir.to_s, "SUPPORT_DB_HOST" => "127.0.0.1", "SUPPORT_DB_PORT" => "1" },
                            "node", "scripts/check.js", chdir: machine.to_s)
  expect(output).to match(/#{line}/)
end

Given('a published file says {string}') do |text|
  @published_dir = Pathname.new(Dir.mktmpdir("published"))
  @published_dir.join("guide.md").write(text)
end

When('personal details are removed from the published code') do
  SupportConsoleCodeArchive.redact_personal_details(@published_dir)
end

Then('the published file says {string}') do |text|
  expect(@published_dir.join("guide.md").read).to eq(text)
  @published_dir.rmtree
end

# --- the lookup record and alert ----------------------------------------------------------------------------

Given('the relay answers {string} after a lookup that hid {int} values') do |text, count|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, queries: [{ sql: "SELECT full_name, PAN FROM investor_kycs", outcome: "ran", row_count: 12,
                                                                    hide_pii: true, masked_count: count, flagged: false }]))
end

Given('the relay answers {string} after personal data was caught in {string}') do |text, field|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, queries: [{ sql: "SELECT reference_no FROM capital_remittance_payments", outcome: "ran", row_count: 2,
                                                                    hide_pii: true, flagged: true, reason: "personal data caught: #{field}" }]))
end

Then('the lookup is recorded as {string} with {int} hidden values') do |mode, count|
  query = SupportConsoleQuery.order(:id).last
  expect([query.hide_pii, query.masked_count]).to eq([mode == "hidden", count])
end

Then('the super user {string} is told {string}') do |first_name, message|
  user = @support_console_users.fetch(first_name)
  expect(Noticed::Notification.where(recipient: user).map(&:message)).to include(message)
end
