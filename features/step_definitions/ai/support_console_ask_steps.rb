# frozen_string_literal: true

# Asking, streaming and stopping — features/ai/support_console/ask.feature.
# The relay is SupportConsoleRelayStub (features/support/support_console_relay_stub.rb).

# A question with personal data hidden, the default, goes to /turns/hidden (support-console-no-pii X18).
TURNS_URL = %r{\A#{Regexp.escape(SupportConsoleRelayStub::URL)}(:80)?/turns(/hidden)?\z}
STOP_URL = "#{SupportConsoleRelayStub::URL}/turns/current".freeze

# Each stubbed turn answers in order; the last one repeats.
def stub_relay_turns(*bodies)
  responses = bodies.map { |body| body.is_a?(Hash) ? body : { status: 200, body: body } }
  WebMock::API.stub_request(:post, TURNS_URL).to_return(*responses)
  WebMock::API.stub_request(:delete, STOP_URL).to_return(status: 204)
end

# @return [Array<Hash>] the parsed bodies of the questions Rails posted
def relay_turn_requests
  relay_turn_signatures.map { |sig| JSON.parse(sig.body) }
end

# WebMock normalises URIs (adds :80), so match on host and path.
#
# @return [Array<WebMock::RequestSignature>] the questions Rails posted, in order
def relay_turn_signatures
  relay = URI(SupportConsoleRelayStub::URL)
  WebMock::RequestRegistry.instance.requested_signatures.hash.keys
                          .select { |sig| sig.method == :post && sig.uri.host == relay.host && ["/turns", "/turns/hidden"].include?(sig.uri.path) }
end

Given('the relay answers {string}') do |text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text))
end

Given('the relay answers {string} with Claude session {string}') do |text, session_id|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, claude_session_id: session_id))
end

Given('the relay answers {string} and then {string}') do |first, second|
  stub_relay_turns(SupportConsoleRelayStub.answer(first, claude_session_id: "cs-first"),
                   SupportConsoleRelayStub.answer(second, claude_session_id: "cs-second"))
end

Given('the relay answers {string} with replica lag {int} seconds') do |text, lag|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, lag_seconds: lag))
end

Given('the relay answers {string} on code version {string} and then {string} on code version {string}') do |t1, rev1, t2, rev2|
  stub_relay_turns(SupportConsoleRelayStub.answer(t1, code_rev: rev1), SupportConsoleRelayStub.answer(t2, code_rev: rev2))
end

Given('the relay answers {string} after a denied Bash attempt') do |text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, progress: ["Tool denied: Bash"]))
end

Given('the relay says a turn is already running') do
  stub_relay_turns({ status: 409, body: "" })
end

Given('the relay fails with status {int}') do |status|
  stub_relay_turns({ status: status, body: "" })
end

Given('the relay is unreachable') do
  WebMock::API.stub_request(:post, TURNS_URL).to_raise(Errno::ECONNREFUSED)
end

Given('the relay stream goes quiet') do
  WebMock::API.stub_request(:post, TURNS_URL).to_raise(Net::ReadTimeout)
  WebMock::API.stub_request(:delete, STOP_URL).to_return(status: 204)
end

Given('the relay reports the error {string}') do |code|
  stub_relay_turns(SupportConsoleRelayStub.error(code))
end

When('I ask {string}') do |question|
  fill_in "support-console-question", with: question
  # The composer's own Ask, by id: suggested questions carry Ask buttons too (H16, H17).
  click_button "support-console-ask"
end

When('I ask a question of {int} characters') do |length|
  fill_in "support-console-question", with: "a" * length
  click_button "support-console-ask"
end

When('I press Ask with an empty question') do
  fill_in "support-console-question", with: ""
  click_button "support-console-ask"
end

Then('I see the answer {string}') do |text|
  within("#support-console-messages") { expect(page).to have_content(text) }
end

Then('I see no answer') do
  expect(AgentChatMessage.where(role: "assistant").count).to eq(0)
end

Then('the footer shows {string}') do |text|
  expect(page).to have_css("#support-console-footer", text: text)
end

Then('the footer is highlighted as a warning') do
  expect(page).to have_css("#support-console-footer.text-danger")
end

Then('the footer is not highlighted') do
  expect(page).to have_no_css("#support-console-footer.text-danger")
  expect(page).to have_css("#support-console-footer")
end

Then('the question box contains {string}') do |text|
  expect(find_field("support-console-question").value).to eq(text)
end

Then('the relay was asked to resume Claude session {string}') do |session_id|
  expect(relay_turn_requests.last["resume_id"]).to eq(session_id)
end

Then('the first turn did not resume any session') do
  expect(relay_turn_requests.first["resume_id"]).to be_nil
end

Then('the brief sent to the relay names only {string}') do |entity_name|
  brief = relay_turn_requests.last["brief"]
  entity = support_console_entity(entity_name)
  expect(brief).to include("#{entity.name} (entity_id #{entity.id})")
  (@support_console_entities.values - [entity]).each { |other| expect(brief).not_to include(other.name) }
  expect(relay_turn_requests.last["entity_id"]).to eq(entity.id)
end

Then('the brief sent to the relay says {string}') do |text|
  expect(relay_turn_requests.last["brief"]).to include(text)
end

Then('the turn was sent only to this environment\'s relay, correctly signed') do
  signature = relay_turn_signatures.first
  expect(signature).to be_present
  timestamp = signature.headers["X-Timestamp"]
  expected = OpenSSL::HMAC.hexdigest("SHA256", SupportConsoleRelayStub::SECRET, "#{timestamp}.POST.#{signature.uri.path}.#{signature.body}")
  expect(signature.headers["X-Signature"]).to eq(expected)
end

Then('the relay was asked to stop the turn') do
  WebMock::API.assert_requested(:delete, STOP_URL)
end

Then('the relay was not called') do
  WebMock::API.assert_not_requested(:post, TURNS_URL)
end

# While a turn runs the composer's send button becomes Stop, so there is no Ask to press.
Then('Stop replaces Ask') do
  expect(page).to have_button("Stop")
  expect(page).to have_no_button("Ask")
end

Then('Ask is enabled') do
  expect(page).to have_button("Ask", disabled: false)
  expect(page).to have_no_button("Stop")
end

# A conversation whose latest turn is still running — for Stop (E9) and double submits (E4).
Given('{string} has a conversation about {string} with a turn still running') do |first_name, entity_name|
  user = @support_console_users.fetch(first_name)
  @running_session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: user,
                                              chattable: support_console_entity(entity_name), channel: "web", status: "active")
  @running_session.agent_chat_messages.create!(role: "user", content: "Why is the balance zero?", channel: "web")
  @running_message = @running_session.agent_chat_messages.create!(role: "assistant", content: "Working…", channel: "web",
                                                                  metadata: { "turn_status" => "running" })
  WebMock::API.stub_request(:delete, STOP_URL).to_return(status: 204)
end

When('I open that conversation') do
  visit support_console_entity_path(@running_session.chattable, session_id: @running_session.id)
end

When('I press Stop') do
  click_button "Stop"
end

When('I post a question to that conversation directly') do
  page.driver.submit :post, support_console_turns_path(@running_session.chattable),
                     { session_id: @running_session.id, question: "Second question" }
end

Given('{string} has {int} conversations about {string} started on {string}') do |first_name, _count, entity_name, dates|
  user = @support_console_users.fetch(first_name)
  dates.split(",").map(&:strip).each do |date|
    time = Date.parse(date).in_time_zone.change(hour: 10)
    session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: user, chattable: support_console_entity(entity_name),
                                       channel: "web", status: "active", created_at: time, updated_at: time)
    session.agent_chat_messages.create!(role: "user", content: "Question from #{date}", channel: "web", created_at: time)
  end
end

Then('the conversations are listed newest first as {string}') do |questions|
  rows = all("#support-console-conversations [data-role='first-question']").map(&:text)
  expect(rows).to eq(questions.split(",").map(&:strip))
end

# E8 — the mapping changes between the question being queued and the job running.
Given("{string} has a queued question about {string}") do |first_name, entity_name|
  user = @support_console_users.fetch(first_name)
  session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: user,
                                     chattable: support_console_entity(entity_name), channel: "web", status: "active")
  session.agent_chat_messages.create!(role: "user", content: "Why is the balance zero?", channel: "web")
  @queued_message = session.agent_chat_messages.create!(role: "assistant", content: "Working…", channel: "web",
                                                        metadata: { "turn_status" => "queued" })
end

When('the queued turn runs') do
  SupportConsoleTurnJob.perform_now(@queued_message.id)
end

Then('the queued turn is refused with {string}') do |text|
  @queued_message.reload
  expect(@queued_message.metadata["turn_status"]).to eq("refused")
  expect(@queued_message.content).to include(text)
end

When('I post a question about {string} directly') do |entity_name|
  page.driver.submit :post, support_console_turns_path(support_console_entity(entity_name)), { question: "Show me everything" }
end

When("I open {string}'s conversation about {string} through {string}") do |first_name, other_entity, entity_name|
  user = @support_console_users.fetch(first_name)
  other = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: user,
                                   chattable: support_console_entity(other_entity), channel: "web", status: "active")
  visit support_console_entity_path(support_console_entity(entity_name), session_id: other.id)
end

Then('no support console messages were created') do
  expect(AgentChatMessage.count).to eq(0)
end

# E25 — every Turbo broadcast raises, as it did for a Sidekiq without the new helper.
Given('live updates fail to render') do
  allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to).and_raise(ActionView::MissingTemplate.new([], "x", [], false, "x"))
end

# X33 — the real case had progress steps and a short answer, so no text broadcast carried the answer
Given('the relay answers {string} after looking up data') do |text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text, progress: ["Searching the code for Overpaid", "Looking up data"]))
end

# X33 — keeps every live update the job sends, as the open page would receive them
Given('live updates are recorded') do
  @live_updates = []
  allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to).and_wrap_original do |original, *args, **kwargs|
    @live_updates << kwargs
    original.call(*args, **kwargs)
  end
end

Then('the last live update of the answer shows {string} as completed') do |text|
  message = AgentChatMessage.where(role: "assistant").order(:id).last
  update = @live_updates.rfind { |u| u[:target] == ActionView::RecordIdentifier.dom_id(message) }
  expect(update).to be_present
  expect(update[:locals][:content]).to include(text)
  expect(update[:locals][:metadata]["turn_status"]).to eq("completed")
end

When('I open the Support Console for {string} conversation again') do |entity_name|
  session = AgentChatSession.where(chattable: support_console_entity(entity_name)).order(:id).last
  visit support_console_entity_path(session.chattable, session_id: session.id)
end

Then('the last turn is completed') do
  expect(AgentChatMessage.where(role: "assistant").order(:id).last.metadata["turn_status"]).to eq("completed")
end

Given('that running turn started {int} minutes ago') do |minutes|
  @running_message.update_columns(created_at: minutes.minutes.ago)
end

# E29, E31 — the model chosen per question.
When('I choose the model {string}') do |label|
  select label, from: "support-console-model"
end

Then('the model selector shows {string}') do |label|
  expect(page).to have_select("support-console-model", selected: label)
end

Then('the relay was asked to use {string}') do |name|
  expect(relay_turn_requests.last["model"]).to eq(name)
end

Then('the answer is labelled {string}') do |label|
  expect(all("[data-role='model']").last.text).to include(label)
end

When('I post a question about {string} directly with the model {string}') do |entity_name, model|
  page.driver.submit :post, support_console_turns_path(support_console_entity(entity_name)), { question: "Why?", model: model }
end

# X23 — a follow-up another support user queued in Meera's conversation.
Given("{string} has a queued follow-up in {string}'s conversation about {string}") do |asker_name, starter_name, entity_name|
  asker = @support_console_users.fetch(asker_name)
  session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: @support_console_users.fetch(starter_name),
                                     chattable: support_console_entity(entity_name), channel: "web", status: "active")
  session.agent_chat_messages.create!(role: "user", content: "And for Q4?", channel: "web", metadata: { "asked_by_id" => asker.id })
  @queued_message = session.agent_chat_messages.create!(role: "assistant", content: "Working…", channel: "web",
                                                        metadata: { "turn_status" => "queued", "asked_by_id" => asker.id })
end

# X24 — nothing in an answer loads by itself.
Then('the answer shows no image') do
  within("#support-console-messages") { expect(page).to have_no_css("img") }
end

Then('the answer links to {string} in a new tab') do |href|
  within("#support-console-messages") do
    expect(page).to have_css("a[href='#{href}'][target='_blank'][rel~='noopener']")
  end
end

# H13 / E40 / E41 / X36 — an answer written over several lines, as the brief's layout asks.
Given('the relay answers:') do |text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text))
end

Then('the answer shows a {string} card saying {string}') do |title, text|
  within("#support-console-messages .aic-answer-body") do
    card = find(".card", text: title, match: :first)
    expect(card).to have_css(".card-header h6", text: title)
    expect(card).to have_content(text)
  end
end

Then('the answer shows the stat card {string} with {string}') do |label, value|
  within("#support-console-messages .aic-answer-body") do
    card = find(".card.aic-figure", text: label)
    expect(card).to have_css(".aic-figure-label", text: label)
    expect(card).to have_css(".aic-figure-value", text: value)
  end
end

Then('the answer shows no stat cards') do
  within("#support-console-messages .aic-answer-body") { expect(page).to have_no_css(".aic-figure") }
end

Then('the answer lists the question {string}') do |question|
  within("#support-console-messages .aic-answer-body") do
    expect(page).to have_css(".list-group .list-group-item", text: question)
  end
end

Then('the answer shows a Bootstrap table with the cell {string}') do |cell|
  within("#support-console-messages .aic-answer-body") do
    expect(page).to have_css(".card .table-responsive table.table td", text: cell)
  end
end

Then('the answer shows the bullet {string}') do |text|
  within("#support-console-messages .aic-answer-body") { expect(page).to have_css("ul > li", text: text) }
end

Then('the answer shows {string} as a callout') do |text|
  within("#support-console-messages .aic-answer-body") { expect(page).to have_css("blockquote.alert", text: text) }
end

Then('the answer has no class or data attribute of its own around {string}') do |text|
  within("#support-console-messages .aic-answer-body") do
    expect(page).to have_css("p", text: text, visible: :all)
    expect(page).to have_no_css(".d-none", visible: :all)
    expect(page).to have_no_css("[data-controller]", visible: :all)
  end
end

Then('the sources section holds {string} and {string}') do |heading, text|
  within("#support-console-messages details.aic-sources .aic-sources-body", visible: :all) do
    expect(page).to have_css("h3", text: heading.delete_prefix("### "), visible: :all)
    expect(page).to have_text(:all, text, normalize_ws: true)
  end
end

# E43 — the first turn answers with follow-ups, the next one fails.
Given('the relay answers this and then fails with status {int}:') do |status, text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text), { status: status, body: "" })
end

Then('the follow-ups above the box are:') do |table|
  buttons = all("#support-console-follow-ups button[data-action='ai-chat-thread#fill']").map { |b| b.text.squish }
  expect(buttons).to eq(table.raw.flatten)
end

Then('a follow-up puts {string} in the box') do |question|
  expect(page).to have_css("#support-console-follow-ups button[data-action='ai-chat-thread#fill'][data-prompt='#{question}']")
end

Then('there are no follow-ups above the box') do
  expect(page).to have_no_css("#support-console-follow-ups")
end

Then('the answer does not show {string}') do |text|
  within("#support-console-messages .aic-answer-body") { expect(page).to have_no_content(text) }
end

Then('no follow-up holds markup') do
  expect(page).to have_no_css("#support-console-follow-ups button[data-action='ai-chat-thread#fill'] *")
end

# H15 — a sidebar row: who started the conversation, when it last changed, and its latest status.
Then('the sidebar row {string} shows {string}\'s name, the time and the badge {string}') do |question, first_name, badge|
  user = @support_console_users.fetch(first_name)
  row = find("#support-console-conversations .aic-conversation", text: question)
  time = I18n.l(@running_session.reload.updated_at, format: :time_only)
  expect(row).to have_css("[data-role='meta']", text: "#{user.full_name} · #{time}")
  expect(row).to have_css("[data-role='status'].badge", text: badge)
end

# E46 — a first question pasted with quote marks around it.
Given('{string} has a conversation about {string} that started with {string}') do |first_name, entity_name, question|
  session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: @support_console_users.fetch(first_name),
                                     chattable: support_console_entity(entity_name), channel: "web", status: "active")
  session.agent_chat_messages.create!(role: "user", content: question, channel: "web")
end

Then('the sidebar search box is shown') do
  expect(page).to have_field("support-console-search", type: "search")
end

Then('the sidebar footer says {string}') do |text|
  within(".aic-sidebar") { expect(page).to have_css(".border-top", text: text) }
end

# H16 — a question in an answer's Questions card sends itself from its Ask button.
Then('the question {string} has an Ask button') do |question|
  within("#support-console-messages .list-group") do
    expect(page).to have_css(".list-group-item button[data-action='ai-chat-thread#askNow'][data-prompt='#{question}']", text: "Ask")
  end
end

# H17 — a follow-up above the box sends itself from its Ask button.
Then('the follow-up {string} has an Ask button') do |question|
  expect(page).to have_css("#support-console-follow-ups .btn-group button[data-action='ai-chat-thread#askNow'][data-prompt='#{question}']",
                           text: "Ask")
end

# E47 — underscores inside names (KMH_01, fund_id) are not emphasis.
Then('the answer shows no italics') do
  within("#support-console-messages .aic-answer-body") { expect(page).to have_no_css("em") }
end

# E48 — the first turn answers with follow-ups, the next one with something else.
Given('the relay answers this and then {string}:') do |second, text|
  stub_relay_turns(SupportConsoleRelayStub.answer(text), SupportConsoleRelayStub.answer(second))
end

# H18 — an answer with two follow-ups, the first of them asked and still being answered.
Given('{string} has a conversation about {string} that suggested {string} and {string}, now answering {string}') do |first_name, entity_name, first, second, asked|
  @running_session = AgentChatSession.create!(support_agent: SupportConsoleAgent.record, analyst: @support_console_users.fetch(first_name),
                                              chattable: support_console_entity(entity_name), channel: "web", status: "active")
  @running_session.agent_chat_messages.create!(role: "user", content: "How many are unapproved?", channel: "web")
  @running_session.agent_chat_messages.create!(role: "assistant", content: "## Summary\n4.\n\n## Follow-ups\n- #{first}\n- #{second}",
                                               channel: "web", metadata: { "turn_status" => "completed" })
  @running_session.agent_chat_messages.create!(role: "user", content: asked, channel: "web")
  @running_session.agent_chat_messages.create!(role: "assistant", content: "Working…", channel: "web",
                                               metadata: { "turn_status" => "running" })
end

Then('the follow-up {string} is marked asked') do |question|
  expect(page).to have_css("#support-console-follow-ups [data-role='asked'] button[disabled]", text: question)
  expect(page).to have_css("#support-console-follow-ups [data-role='asked'] button[disabled]", text: "Asked")
end

Then('the follow-up Ask buttons are disabled') do
  expect(page).to have_css("#support-console-follow-ups button[data-action='ai-chat-thread#askNow'][disabled]")
  expect(page).to have_no_css("#support-console-follow-ups button[data-action='ai-chat-thread#askNow']:not([disabled])")
end

# E49 — a fund for the client, so the brief lists it with its currency.
Given('the client {string} has a fund {string} in {string}') do |entity_name, fund_name, currency|
  FactoryBot.create(:fund, entity: support_console_entity(entity_name), name: fund_name, currency: currency)
end

Then('the question is shown as a Bootstrap bubble') do
  within("#support-console-messages") { expect(page).to have_css(".aic-question.bg-body-tertiary.rounded-4") }
end

# X25 — the machine sends the session id, then the stream ends without a result (a stop or a crash).
Given('the relay starts Claude session {string} and then the stream ends') do |claude_session_id|
  stub_relay_turns(SupportConsoleRelayStub.ndjson([{ type: "session", claude_session_id: claude_session_id },
                                                   { type: "progress", text: "Reading the code" }]))
end

Then('the last turn records Claude session {string}') do |claude_session_id|
  expect(AgentChatMessage.where(role: "assistant").order(:id).last.metadata["claude_session_id"]).to eq(claude_session_id)
end

# X26 — queued long ago, picked up by a job only recently.
Given('that running turn was queued {int} minutes ago and started {int} minutes ago') do |queued, started|
  @running_message.update_columns(created_at: queued.minutes.ago,
                                  metadata: @running_message.metadata.merge("started_at" => started.minutes.ago.iso8601))
end

# X28, X29 — which machine failures alert the team.
Given('error reports are watched') do
  @error_reports = []
  allow(ErrorReport).to receive(:notify) { |error, **_context| @error_reports << error.message }
end

Then('no error report was sent') do
  expect(@error_reports).to be_empty
end

Then('an error report says {string}') do |text|
  expect(@error_reports).to include(a_string_including(text))
end
