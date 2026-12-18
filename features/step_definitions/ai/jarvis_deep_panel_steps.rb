# frozen_string_literal: true

# Steps for add-jarvis-slow-brain phase 5 delivery in a browser (features/ai/jarvis/jarvis_deep_panel.feature, the browser scenarios of the
# security feature). The run is queued by the panel's own Dig deeper click and then finished BY THE STEP: it writes what the job writes (the
# lookups, the saved answer, the checks, the status) and broadcasts the card, so the Turbo stream, the card, the read-only Live turn and the lit
# points are the real ones. The model and the evidence call are never run (Gemini is the scripted client, the checks come from the K1 draft).
module JarvisDeepPanelSteps
  # The finished run's saved answer: the draft through the real filter, in the user's own Support Assistant conversation
  def dp_save_answer(run, filtered)
    agent = JarvisDeepRun.support_agent_for(run.user)
    chat_session = GenericChatAgent.session_for(support_agent: agent, target: agent, analyst: run.user, channel: "web")
    chat_session.agent_chat_messages.create!(role: "assistant", content: filtered, channel: "web",
                                             metadata: { "request_id" => run.request_id, "via" => "jarvis", "jarvis_deep_run_id" => run.id })
  end

  def dp_store_lookups(run)
    @da_lookups ||= JarvisDeepAnswerSteps::LOOKUPS.transform_values(&:dup)
    refs = JarvisCallRefs.new(run)
    @da_lookups.each do |ref, (tool, result)|
      SupportAssistantRead.create!(user: run.user, entity: run.entity, request_id: run.request_id, tool: tool, outcome: "ok", code_rev: "t", call_ref: ref)
      refs.send(:store, ref, result.to_json)
    end
  end

  # The run the panel's Dig deeper click created (the click returns at once; the server makes the run a moment later)
  def dp_queued_run
    run = nil
    eventually { expect(run = jv_run).not_to be_nil }
    run
  end

  # A deep run belongs to a session; a scenario that never starts Jarvis still needs one to hang its finished runs on
  def dp_ensure_session
    return if jv_session

    JarvisSession.create!(entity_id: @user.entity_id, user_id: @user.id, status: "ended", ended_at: Time.current, expires_at: 1.hour.ago,
                          live_model: "gemini-test", lookup_limit: 1, minute_limit: 1)
  end

  # Runs what JarvisDeepRunJob#finish does after the engine, for the panel's queued run, then broadcasts the card
  def dp_finish_run(seconds, draft: @da_draft || JarvisDeepAnswerSteps::K1.dup)
    run = dp_queued_run
    run.claim!
    run.update_columns(started_at: seconds.seconds.ago)
    dp_store_lookups(run)
    filtered = SupportAssistantAnswerFilter.new.call(draft)
    message = dp_save_answer(run, filtered)
    JarvisDeepChecks.call(run, filtered)
    run.transition!("done", finished_at: Time.current, agent_chat_message_id: message.id, quick: seconds <= JarvisDeepRunTimerJob::QUICK_MARK.to_i)
    JarvisDeepBroadcast.replace(run)
    run
  end

  # A finished run left in the database before the page loads (Ready answers)
  def dp_ready_run(finished_ago:, question: "Why is the fee different?", status: "done")
    dp_ensure_session
    run = jv_make_run(status: status, created_at: Time.current - finished_ago - 2.minutes, started_at: Time.current - finished_ago - 2.minutes, question: question)
    run.update_columns(finished_at: Time.current - finished_ago, quick: false)
    run
  end
end
World(JarvisDeepPanelSteps)

# ── Setup ──

When("the queued deep run finishes after {int} seconds with the checked draft") { |seconds| dp_finish_run(seconds) }

When("the queued deep run finishes after {int} minutes with the checked draft") { |minutes| dp_finish_run(minutes * 60) }

When("the queued deep run fails") do
  run = dp_queued_run
  run.claim!
  run.transition!("failed", failure: "timed_out", finished_at: Time.current)
  JarvisDeepBroadcast.replace(run)
end

Given("the evidence check says point {int} is not supported") { |n| allow(LlmService).to receive(:ruby_llm_chat).and_return(JarvisDeepAnswerSteps::FakeChat.new([n])) }

Given("Meera has a deep run that finished {int} minutes ago with the checked draft") do |minutes|
  dp_ensure_session
  dp_finish_existing(jv_make_run(status: "running", started_at: (minutes + 2).minutes.ago), minutes)
end

def dp_finish_existing(run, minutes)
  dp_store_lookups(run)
  filtered = SupportAssistantAnswerFilter.new.call(@da_draft || JarvisDeepAnswerSteps::K1.dup)
  message = dp_save_answer(run, filtered)
  JarvisDeepChecks.call(run, filtered)
  run.update_columns(status: "done", finished_at: minutes.minutes.ago, agent_chat_message_id: message.id, quick: false)
end

Given("Meera has {int} ready deep runs, {int} of them finished {int} days ago") do |total, old, days|
  (total - old).times { |i| dp_ready_run(finished_ago: (i + 1).minutes, question: "Recent question #{i + 1}") }
  old.times { |i| dp_ready_run(finished_ago: days.days + (i + 1).minutes, question: "Old question #{i + 1}") }
end

When("Meera reopens the dashboard") do
  visit("/")
  wait_for_page_to_settle
end

Given("alerts in the page are counted") do
  page.execute_script("window.__jarvisAlerts = 0; window.alert = () => { window.__jarvisAlerts += 1 }")
end

Given("the browser's speech is replaced by a recorder") do
  page.execute_script(<<~JS)
    window.__spoken = []
    Object.defineProperty(window, "speechSynthesis", { configurable: true, value: { speak: (u) => window.__spoken.push(u.text), cancel() {} } })
  JS
end

# ── Actions ──

When("Meera clicks Ready answers in the panel") do
  within(JARVIS_PANEL) { click_button("Ready answers") }
end

When("Meera opens the ready answer {string}") do |question|
  within("#{JARVIS_PANEL} .jv-ready") { click_button(question) }
end

When("Meera clicks Play on the answer card") do
  within("#{JARVIS_PANEL} .jv-deep-answer") { click_button("Play") }
end

# ── Outcomes ──

def dp_card = find("#{JARVIS_PANEL} .jv-deep-answer", wait: 15)

Then("the panel shows the answer card") do
  expect(page).to have_css("#{JARVIS_PANEL} .jv-deep-answer[data-state='done']", wait: 15)
end

Then("the answer card shows the tile {string} reading {string} with {string}") do |label, value, note|
  tile = dp_card.find("[data-jarvis-figures] .card", text: label, match: :first)
  expect(tile).to have_text(value)
  expect(tile).to have_text(note)
end

Then("the answer card has {int} figure tiles") { |count| expect(dp_card).to have_css("[data-jarvis-figures] .card", count: count) }

Then("the answer card lists {int} key points") { |count| expect(dp_card).to have_css("[data-jarvis-point]", count: count) }

Then("the answer card lists the key point {string}") { |text| expect(dp_card).to have_css("[data-jarvis-point]", text: text) }

Then("the answer card shows the verdict {string}") { |text| expect(dp_card.text).to match(/Verdict:\s*#{Regexp.escape(text)}/) }

Then("the answer card's {string} section holds {string}") do |label, text|
  section = dp_card.find("details", text: label, match: :first)
  section.find("summary").click
  expect(section).to have_text(text)
end

Then("the answer card offers {string}") { |text| expect(dp_card).to have_selector(:link_or_button, text) }

Then("the fake Gemini was asked to read exactly the run's spoken text") do
  expected = jv_run.reload.spoken_text
  expect(expected).to include("Kotak pays more")
  eventually { expect(page.evaluate_script("window.__jarvisFakeReads || []")).to eq([expected]) }
end

Then("the fake Gemini was asked to read exactly {string}") do |text|
  eventually { expect(page.evaluate_script("window.__jarvisFakeReads || []")).to eq([text]) }
end

Then("the fake Gemini was asked to read nothing") do
  sleep 1 # a read, if one were going to start, starts as soon as the card lands
  expect(page.evaluate_script("window.__jarvisFakeReads || []")).to eq([])
end

Then("the key points were lit in the order {string}") do |order|
  expect(page).to have_css("#{JARVIS_PANEL} .jv-deep-answer[data-jarvis-lit-seen='#{order}']", wait: 10)
end

Then("no key point was lit") do
  expect(page).to have_no_css("#{JARVIS_PANEL} .jv-deep-answer[data-jarvis-lit-seen]")
  expect(page).to have_no_css("#{JARVIS_PANEL} .jv-point.is-lit")
end

Then("the card says the answer was read as written") do
  expect(page).to have_css("#{JARVIS_PANEL} .jv-deep-answer[data-jarvis-read-match='true']", wait: 10)
end

Then("the launcher badge reads {string}") do |text|
  eventually { expect(find("#{JARVIS_PANEL} .jv-ready-count", match: :first, visible: :all).text(:all)).to include(text) }
  expect(page).to have_no_css("#{JARVIS_PANEL} .jv-ready-count.d-none")
end

Then("the launcher badge is gone") { expect(page).to have_css("#{JARVIS_PANEL} .jv-ready-count.d-none", visible: :all, wait: 10) }

Then("the deep run is marked delivered") do
  eventually { expect(jv_run.reload.delivered_at).not_to be_nil }
end

Then("the deep run is not marked delivered") { expect(jv_run.reload.delivered_at).to be_nil }

Then("the browser spoke {string}") do |text|
  eventually { expect(page.evaluate_script("window.__spoken || []")).to eq([text]) }
end

Then("the browser spoke the run's spoken text") do
  expected = jv_run.reload.spoken_text
  eventually { expect(page.evaluate_script("window.__spoken || []")).to eq([expected]) }
end

Then("the Ready answers list shows {int} answers") do |count|
  expect(page).to have_css("#{JARVIS_PANEL} .jv-ready li[data-jarvis-ready-run]", count: count, wait: 10)
end

Then("the Ready answers list has no {string}") do |text|
  expect(page).to have_no_css("#{JARVIS_PANEL} .jv-ready", text: text)
end

Then("opening Ready answers ran at most {int} queries on deep runs") do |max|
  @dp_sql = []
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    @dp_sql << payload[:sql] if payload[:sql].to_s.match?(/\A\s*SELECT/i) && payload[:sql].to_s.include?("jarvis_deep_runs") && payload[:name] != "SCHEMA"
  end
  within(JARVIS_PANEL) { click_button("Ready answers") }
  expect(page).to have_css("#{JARVIS_PANEL} .jv-ready li[data-jarvis-ready-run]", wait: 10)
  ActiveSupport::Notifications.unsubscribe(subscriber)
  expect(@dp_sql.size).to be <= max, "ran #{@dp_sql.size} queries on jarvis_deep_runs:\n#{@dp_sql.map { |sql| sql[0, 200] }.join("\n")}"
end

Then("the answer card shows {string} with no image") do |text|
  card = dp_card
  expect(card).to have_text(text)
  expect(card).to have_no_css("img")
end

# The filter already removed the tag from the saved answer; this proves the card does not rely on that: handed the raw text, ERB escapes it
Then("the card markup shows a key point holding {string} as escaped text") do |text|
  run = jv_run.reload
  points = run.key_points.dup
  points[0] = points[0].merge("text" => text)
  run.update_columns(key_points: points)
  html = JarvisDeepDelivery.card_html(run)
  expect(html).to include(ERB::Util.html_escape(text))
  expect(html).not_to include("<img")
end

Then("no alert was shown") { expect(page.evaluate_script("window.__jarvisAlerts || 0")).to eq(0) }

Then("nothing but the run's spoken text was sent to the fake Gemini about the answer") do
  spoken = jv_run.reload.spoken_text
  sent = page.evaluate_script("(window.__jarvisFakeReads || []).concat(window.__jarvisFakeTexts || [], window.__jarvisFakeNotes || [])")
  expect(page.evaluate_script("window.__jarvisFakeReads || []")).to eq([spoken])
  expect(sent.join(" ")).not_to match(%r{FeeCalculator|app/models|read_code})
end

Then("the panel shows the failure card with {string}") do |text|
  expect(page).to have_css("#{JARVIS_PANEL} .jv-deep-answer[data-state='failed']", wait: 15)
  expect(find("#{JARVIS_PANEL} .jv-deep-answer")).to have_link(text)
end
