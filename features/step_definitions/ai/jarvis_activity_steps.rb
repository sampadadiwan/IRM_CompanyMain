# frozen_string_literal: true

# Steps for jarvis_activity.feature and the activity scenarios of jarvis_console_isolation.feature (add-jarvis-console Phase 6).
# Turns are written straight to the model (the browser's report is covered by jarvis_turn_timings.feature); the screen is driven in-process.
module JarvisActivitySteps
  def jarvis_history_session(user, version: 1)
    @jarvis_history ||= {}
    @jarvis_history[user.id] ||= JarvisSession.create!(entity_id: user.entity_id, user_id: user.id, status: "ended", expires_at: 1.hour.ago,
                                                       live_model: "gemini-live-1", lookup_limit: 150, minute_limit: 30, house_rules_version: version)
  end

  def jarvis_history_turn(user, seq, heard, spoken, created: Time.current, **attributes)
    session = jarvis_history_session(user)
    turn = JarvisTurn.create!({ jarvis_session: session, entity_id: user.entity_id, user_id: user.id, turn_seq: seq, heard_text: heard, spoken_text: spoken }.merge(attributes))
    turn.update_columns(created_at: created)
    turn
  end

  def jarvis_history_lookup(turn, call_ref, outcome: "ok", **attributes)
    JarvisLookup.create!({ jarvis_session_id: turn.jarvis_session_id, entity_id: turn.entity_id, user_id: turn.user_id, turn_seq: turn.turn_seq, call_ref:,
                           tool_name: "list_capital_remittances", outcome:, row_count: 7, args_summary: "capital_call_id_eq=4", server_ms: 120, for_model_bytes: 2048,
                           duration_ms: 100 }.merge(attributes))
  end

  def jarvis_rows = page.all("#jarvis_turns tbody tr")

  def jarvis_card(label)
    page.find("#jarvis_turn_grid_stats .card", text: label).find("h2, h3").text
  end
end

World(JarvisActivitySteps)

# H115 — Meera 3 turns, Arjun 2 turns this week; one Meera turn with a figure not found; one refused lookup
Given("Demo Capital's Jarvis activity this week") do
  meera = jarvis_user_named("Meera")
  arjun = jarvis_user_named("Arjun")
  now = Time.current
  jarvis_history_turn(meera, 1, "compare revenue", "Saffron is up 5.5", created: now - 6.days, first_word_ms: 1500)
  jarvis_history_turn(meera, 2, "undrawn on fund two", "It is 5.1 crore", created: now - 5.days, figure_check: "mismatch", first_word_ms: 2000)
  jarvis_history_turn(meera, 3, "who is late", "Seven investors", created: now - 4.days, first_word_ms: 2500)
  @refused_turn = jarvis_history_turn(arjun, 1, "show Fund III", "I can't read that", created: now - 3.days, first_word_ms: 3000)
  jarvis_history_lookup(@refused_turn, "fc_1", outcome: "refused", reason: "not_allowed")
  jarvis_history_turn(arjun, 2, "list the funds", "Two funds", created: now - 2.days, first_word_ms: 3500)
end

When("{word} opens Jarvis activity") do |first|
  jarvis_sign_in_as(jarvis_user_named(first))
  visit(jarvis_turns_path)
end

When("{word} opens Jarvis activity with {string}") do |first, query|
  jarvis_sign_in_as(jarvis_user_named(first))
  visit("#{jarvis_turns_path}?#{query}")
end

When("{word} opens Jarvis activity from {string}") do |first, from|
  jarvis_sign_in_as(jarvis_user_named(first))
  visit("#{jarvis_turns_path}?from=#{Date.strptime(from, '%d/%m/%Y').iso8601}")
end

When("{word} chooses {string} in {string} and applies the filter") do |_first, option, field|
  find("#jarvis_turns_filter_button").click if page.has_css?("#jarvis_turns_filter_button")
  select(option, from: field)
  click_button("Apply")
end

When("{word} searches the words {string}") do |_first, words|
  fill_in("q", with: words)
  click_button("Apply")
end

When("{word} opens page 2") do |_first|
  visit("#{jarvis_turns_path}?page=2")
end

Then("the activity list has {int} rows") do |count|
  expect(jarvis_rows.size).to eq(count), page.text[0, 1500]
end

Then("the activity list reads, newest first:") do |table|
  expect(jarvis_rows.map { |row| row.find("td:nth-child(3)").text }).to eq(table.raw.flatten)
end

Then("the activity cards read Turns {int}, Flagged figures {int}, Lookups refused or failed {int} and Median first word {string}") do |turns, flagged, refused, median|
  expect([jarvis_card("Turns"), jarvis_card("Flagged figures"), jarvis_card("Lookups refused or failed"), jarvis_card("Median first word")]).to eq([turns.to_s, flagged.to_s, refused.to_s, median])
end

Then("the activity cards read Turns {int} and Flagged figures {int}") do |turns, flagged|
  expect([jarvis_card("Turns"), jarvis_card("Flagged figures")]).to eq([turns.to_s, flagged.to_s])
end

Then("the activity screen has a Person filter") do
  expect(page).to have_select("user_id")
end

Then("the activity screen has no Person filter") do
  expect(page).to have_no_select("user_id")
end

Then("the activity screen says {string}") do |text|
  expect(page).to have_content(text)
end

Then("the activity screen shows only rows from {string}") do |first|
  names = jarvis_rows.map { |row| row.find("td:nth-child(2)").text }
  expect(names.uniq).to eq([first])
end

Then("the activity screen is refused") do
  expect(page).to have_content("Access Denied").or have_current_path(root_path)
  expect(page).to have_no_css("#jarvis_turns")
end

Then("the activity screen says it was not found") do
  expect(page.status_code).to eq(404)
end

Given("{word}'s typed turn {string} is recorded") do |first, heard|
  jarvis_history_turn(jarvis_user_named(first), 9, heard, "Done", input_mode: "text", first_word_ms: 800)
end

Given("Meera has {int} turns this week") do |count|
  meera = jarvis_user_named("Meera")
  count.times { |i| jarvis_history_turn(meera, 100 + i, "question #{i}", "answer #{i}", created: Time.current - i.minutes) }
end

Given("{word} has {int} more turns this week") do |first, count|
  user = jarvis_user_named(first)
  start = JarvisTurn.where(user_id: user.id).maximum(:turn_seq).to_i + 1
  count.times { |i| jarvis_history_turn(user, start + i, "more #{i}", "answer", created: Time.current - (i + 30).minutes) }
end

Given("Demo Capital's Jarvis retention is {int} days") do |days|
  jarvis_setting("Demo Capital").update!(jarvis_retention_days: days)
end

Given("Meera has a turn {int} days ago saying {string}") do |days, heard|
  jarvis_history_turn(jarvis_user_named("Meera"), 50, heard, "ok", created: days.days.ago)
end

# H116 — H114's turn: split timings, one lookup, a figure note
Given("Meera's turn {int} with split timings and figure notes") do |seq|
  meera = jarvis_user_named("Meera")
  @detail_turn = jarvis_history_turn(meera, seq, "who is late on call four", "Seven are late, 4.2 crore", first_tool_ms: 1200, tools_ms: 400, after_tools_ms: 800, first_word_ms: 2400,
                                                                                                          figure_check: "ok", figure_notes: [{ "phrase" => "4.2 crore", "value" => 42_000_000.0, "hedged" => false, "matched" => 42_000_000.0, "ok" => true }])
  jarvis_history_lookup(@detail_turn, "fc_1", row_count: 7)
end

When("Arjun opens that turn") do
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(jarvis_turn_path(@detail_turn))
end

When("Meera opens that turn") do
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  visit(jarvis_turn_path(@detail_turn))
end

Then("the turn page shows the texts, the input {string} and the house rules version {int}") do |input, version|
  expect(page).to have_content("who is late on call four")
  expect(page).to have_content("Seven are late, 4.2 crore")
  expect(page).to have_content(input)
  expect(page).to have_content("House rules version")
  expect(page.find("#jarvis_turn_#{@detail_turn.id}")).to have_content(version.to_s)
end

Then("the timing bar shows {string}, {string} and {string}") do |first, second, third|
  within("#jarvis_turn_timing") { [first, second, third].each { |text| expect(page).to have_content(text) } }
end

Then("the turn page lists the lookup {string} with {int} rows, outcome {string}, took {string} and size {string}") do |tool, rows, outcome, took, size|
  within("#jarvis_turn_lookups") do
    expect(page).to have_content(tool)
    expect(page).to have_content(outcome)
    expect(page).to have_content(took)
    expect(page).to have_content(size)
    expect(page.find("tbody tr td:nth-child(3)").text).to eq(rows.to_s)
  end
end

Then("the turn page shows the figure note {string}") do |text|
  expect(page.find("#jarvis_turn_figures")).to have_content(text)
end

# E172 — the screens cost the same number of queries however many rows
Then("the activity list costs the same number of queries with {int} turns as with {int}") do |more, few|
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  first = jarvis_count_queries { visit(jarvis_turns_path) }
  user = jarvis_user_named("Meera")
  start = JarvisTurn.where(user_id: user.id).maximum(:turn_seq).to_i + 1
  (more - few).times { |i| jarvis_history_turn(user, start + i, "extra #{i}", "answer", created: Time.current - (i + 40).minutes) }
  second = jarvis_count_queries { visit(jarvis_turns_path) }
  expect(second).to eq(first)
  # The screen's own queries are six (cards, count, page, people on the page, lookup counts, people filter) plus the retention setting;
  # the rest is sign-in and the page frame (menu, favourites, notifications), and one for the open plan the Jarvis panel offers
  # to pick up again (jarvis-actions): one query however many plans or turns there are
  expect(first).to be <= 17
end

Then("a turn page costs the same number of queries with {int} lookups as with {int}") do |more, few|
  turn = jarvis_history_turn(jarvis_user_named("Meera"), 70, "budget", "ok")
  few.times { |i| jarvis_history_lookup(turn, "b#{i}") }
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  first = jarvis_count_queries { visit(jarvis_turn_path(turn)) }
  (more - few).times { |i| jarvis_history_lookup(turn, "c#{i}") }
  second = jarvis_count_queries { visit(jarvis_turn_path(turn)) }
  expect(second).to eq(first)
  # 16: the 14 of the turn page, one for the Conversation card's turns (H121) and one for the panel's open plan; the sitting's lookups share one query
  expect(first).to be <= 16
end

# H117 — turn 4 had two lookups; in turn 5 the model asks how it knows
Given("Meera's turn {int} read the lookups {string} and {string}") do |turn, first, second|
  session = jarvis_session_of(@user)
  [[first, "list_capital_calls", 1], [second, "list_capital_remittances", 7]].each do |ref, tool, rows|
    JarvisLookup.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: turn, call_ref: ref, tool_name: tool,
                         outcome: "ok", row_count: rows, args_summary: "fund_id_eq=2")
  end
  JarvisTurn.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: turn, heard_text: "who is late", spoken_text: "Seven")
  @lookups_before = JarvisLookup.count
end

When("Meera's model asks how it knows in turn {int}") do |turn|
  @count_before = jarvis_session_of(@user).reload.lookups_count
  jarvis_tool_call(jarvis_session_of(@user), "ex_#{turn}", "explain_last_answer", {}, turn: turn)
end

Then("the screen shows an evidence card with {int} lookups and a link to turn {int} in Jarvis activity") do |count, turn|
  expect(@jarvis_json["screen_html"]).to include("data-jarvis-evidence")
  expect(@jarvis_json["screen_html"].scan("<tr>").size).to eq(count + 1)
  seq = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect(@jarvis_json["screen_html"]).to include("/jarvis_turns/#{seq.id}")
end

Then("the explanation was not counted or recorded") do
  expect(jarvis_session_of(@user).reload.lookups_count).to eq(@count_before)
  # B4 — the explanation is recorded as a screen action (one row), never as a read
  expect(JarvisLookup.reads.count).to eq(@lookups_before)
  expect(JarvisLookup.where(tool_name: "explain_last_answer").count).to eq(1)
end

# B4 — a turn that also put a table on screen
Given("that turn also put a table on screen") do
  turn = JarvisTurn.find_by!(turn_seq: 3)
  jarvis_history_lookup(turn, "scr_1", tool_name: "show_table", row_count: nil, args_summary: "call_ref: fc_1", server_ms: nil, for_model_bytes: nil)
end

Then("the turn page lists the screen action {string} as {string}") do |tool, badge|
  within("#jarvis_turn_lookups") do
    row = page.find("tbody tr", text: tool)
    expect(row).to have_content(badge)
    expect(row).to have_no_content("Read")
  end
end

When("Meera's model asks how it knows in a first turn") do
  jarvis_tool_call(jarvis_session_of(@user), "ex_1", "explain_last_answer", {}, turn: 1)
end

Then("the answer has no card and the model hears {string}") do |text|
  expect(@jarvis_json["screen_html"]).to be_nil
  expect(@jarvis_json["for_model"]).to eq(text)
end

# X130 — words that look like HTML are shown as words
Given("Meera's turn recorded as heard {string}") do |text|
  jarvis_history_turn(jarvis_user_named("Meera"), 60, text, text)
  @html_turn = JarvisTurn.find_by!(turn_seq: 60)
end

Then("the activity screen has no img element or script from the heard text") do
  expect(page).to have_no_css("#jarvis_turns img")
  expect(page).to have_content("<img src=x onerror=alert(1)>")
end

When("Arjun opens Meera's recorded turn") do
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(jarvis_turn_path(@html_turn))
end

Then("the turn page has no img element from the heard text") do
  expect(page).to have_no_css("#jarvis_turn_#{@html_turn.id} img")
  expect(page).to have_content("<img src=x onerror=alert(1)>")
end

When("Meera opens Arjun's turn by its address") do
  turn = JarvisTurn.find_by!(user_id: jarvis_user_named("Arjun").id)
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  visit(jarvis_turn_path(turn))
end

When("Omar opens a Demo Capital turn by its address") do
  turn = JarvisTurn.find_by!(user_id: jarvis_user_named("Meera").id)
  jarvis_sign_in_as(jarvis_user_named("Omar"))
  visit(jarvis_turn_path(turn))
end

When("Arjun is signed in through Login as by CapHive support and opens Jarvis activity") do
  support_user = FactoryBot.create(:user, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  support_user.add_role(:support)
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  Warden.on_next_request { |proxy| proxy.raw_session[:support_user_id] = support_user.id }
  visit(jarvis_turns_path)
end

When("Meera opens Jarvis activity crafted with {string}") do |query|
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  arjun = jarvis_user_named("Arjun")
  visit("#{jarvis_turns_path}?#{query.gsub('<Arjun>', arjun.id.to_s)}")
end

Given("Jarvis is switched off for Demo Capital but its records remain") do
  firm = jarvis_firm("Demo Capital")
  firm.permissions.unset(:enable_jarvis)
  firm.save!(validate: false)
end

Given("Meera's turns 1 and 2 earlier in the same sitting") do
  meera = jarvis_user_named("Meera")
  jarvis_history_turn(meera, 1, "which funds do we have", "Two funds, Fund I and Fund II", created: 3.minutes.ago)
  jarvis_history_turn(meera, 2, "and the calls", "Four calls this year", created: 2.minutes.ago)
end

Then("the conversation lists turns 1, 2 and 3 in order, with turn 3 marked as this turn") do
  items = page.all("#jarvis_turn_conversation .list-group-item")
  expect(items.map { |item| item.text[/Turn (\d+)/, 1] }).to eq(%w[1 2 3])
  expect(items.last).to have_content("this turn")
  expect(items.last["aria-current"]).to eq("true")
end

Then("the conversation shows {string} and {string}") do |asked, said|
  within("#jarvis_turn_conversation") do
    expect(page).to have_content(asked)
    expect(page).to have_content(said)
  end
end

Then("the conversation shows the lookup {string} under turn {int}") do |tool, seq|
  item = page.all("#jarvis_turn_conversation .list-group-item").find { |row| row.text.include?("Turn #{seq}") }
  expect(item).to have_content(tool)
end

# The conversation is text to read and copy: only the other turns carry a link, and no row is a link itself (owner, Dec 19, 2026)
Then("the conversation's rows are text with an {string} link on the other turns only") do |label|
  within("#jarvis_turn_conversation") do
    expect(page).to have_no_css("a.list-group-item")
    expect(page).to have_link(label, count: page.all(".list-group-item[id^='jarvis_conversation_turn_']").size - 1)
    expect(find(".list-group-item[aria-current='true']")).to have_no_link(label)
  end
end
