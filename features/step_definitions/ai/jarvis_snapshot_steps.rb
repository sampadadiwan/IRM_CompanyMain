# frozen_string_literal: true

# Steps for jarvis_screen_snapshots.feature: screens drawn through the real tool runner (the browser's relay posted directly), then
# the browser's turn report, then Jarvis activity read as a signed-in user.

def jarvis_snapshot_turn(turn)
  JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
end

def jarvis_snapshot_kinds(turn) = Array(jarvis_snapshot_turn(turn).screen_snapshot&.dig("items")).pluck("kind")

Given("Meera's lookup {string} of {string} holds {int} rows") do |call_ref, tool, count|
  rows = Array.new(count) { |i| { "investor" => "Investor #{format('%03d', i)}", "call_amount" => "₹#{1000 + i}.00" } }
  jarvis_cache_lookup(call_ref, tool, rows)
end

Given("Meera's lookup {string} of {string} holds {int} rows of about {int} KB each") do |call_ref, tool, count, kb|
  rows = Array.new(count) { |i| { "investor" => "Investor #{i}", "note" => "x" * (kb * 1024) } }
  jarvis_cache_lookup(call_ref, tool, rows)
end

When("Meera's lookup {string} of {string} is replaced by:") do |call_ref, tool, table|
  jarvis_cache_lookup(call_ref, tool, table.hashes)
end

When("Jarvis shows the table of {string} with the columns {string} in turn {int}") do |call_ref, columns, turn|
  jarvis_tool_call(jarvis_session_of(@user), "sh_#{SecureRandom.hex(3)}", "show_table",
                   { "call_ref" => call_ref, "columns" => columns.split(",").map(&:strip), "title" => "Late" }, turn: turn)
end

Then("Meera's turn {int} has a screen snapshot of {string}") do |turn, kinds|
  expect(jarvis_snapshot_kinds(turn)).to eq(kinds.split(",").map(&:strip))
end

Then("Meera's turn {int} has no screen snapshot") do |turn|
  expect(jarvis_snapshot_turn(turn).screen_snapshot).to be_nil
end

Then("Meera's session has {int} turns") do |count|
  expect(JarvisTurn.where(jarvis_session_id: jarvis_session_of(@user).id).count).to eq(count)
end

Then("Meera's turn {int} was recorded as saying {string}") do |turn, text|
  expect(jarvis_snapshot_turn(turn).spoken_text).to eq(text)
end

Given("Meera's turn {int} asked {string} and Jarvis said {string} with nothing on screen") do |seq, heard, spoken|
  session = jarvis_session_of(@user)
  JarvisTurn.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: seq, heard_text: heard, spoken_text: spoken)
end

When("Arjun opens Meera's turn {int} in Jarvis activity") do |seq|
  turn = jarvis_snapshot_turn(seq)
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(jarvis_turn_path(turn))
  @snapshot_turn = turn
end

Then("the conversation shows the saved table with {string} and {string} and no {string}") do |present, amount, absent|
  within("#jarvis_turn_conversation") do
    expect(page).to have_css("[data-jarvis-snapshot='table'] td", text: present)
    expect(page).to have_css("[data-jarvis-snapshot='table'] td", text: amount)
    expect(page).to have_no_text(absent)
  end
end

Then("the conversation shows a saved bar chart of {int} investors") do |count|
  within("#jarvis_turn_conversation") do
    spec = JSON.parse(find("[data-jarvis-snapshot='chart'] [data-chart-renderer-spec-value]", visible: :all)["data-chart-renderer-spec-value"])
    expect(spec["type"]).to eq("bar")
    expect(spec["data"]["labels"].size).to eq(count)
  end
end

Then("the turn page itself shows the table open") do
  within("#jarvis_turn_screen") { expect(page).to have_css(".collapse.show [data-jarvis-table]") }
end

Then("turn {int} of the conversation has no saved screen") do |seq|
  expect(page).to have_no_css("#jarvis_conversation_snapshot_#{jarvis_snapshot_turn(seq).id}")
end

Then("turn {int} of the conversation has a saved table toggle") do |seq|
  within("#jarvis_conversation_snapshot_#{jarvis_snapshot_turn(seq).id}") { expect(page).to have_button("Show table") }
end

Then("Meera's turn {int} snapshot holds a table of {int} rows that says {string}") do |turn, rows, text|
  table = jarvis_snapshot_turn(turn).screen_snapshot["items"].first
  expect(table["locals"]["rows"].size).to eq(rows)
  expect(table["locals"]["more"]).to eq(text[/\d+/].to_i)
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(jarvis_turn_path(jarvis_snapshot_turn(turn)))
  expect(page).to have_text(text)
end

Then("Meera's turn {int} snapshot is under 64 KB") do |turn|
  expect(jarvis_snapshot_turn(turn).screen_snapshot.to_json.bytesize).to be <= JarvisScreenSnapshot::MAX_BYTES
end

Then("Meera's turn {int} snapshot table says it left rows out") do |turn|
  locals = jarvis_snapshot_turn(turn).screen_snapshot["items"].first["locals"]
  expect(locals["rows"].size).to be < 50
  expect(locals["more"]).to be > 10
end

Then("the conversation says turn {int} was {string}") do |_seq, text|
  within("#jarvis_turn_conversation") { expect(page).to have_text(text) }
end

Then("the conversation does not say {string}") do |text|
  within("#jarvis_turn_conversation") { expect(page).to have_no_text(text) }
end

def jarvis_saved_table(user, seq, days, text = "Kotak")
  session = JarvisSession.find_by(user_id: user.id) || jarvis_history_session(user)
  locals = { "header" => "H", "title" => nil, "columns" => ["investor"], "labels" => { "investor" => "Investor" }, "rows" => [[text]], "more" => 0,
             "totals" => [nil], "total_count" => 1, "show_totals" => false }
  turn = JarvisTurn.create!(jarvis_session: session, entity_id: session.entity_id, user_id: user.id, turn_seq: seq, heard_text: "q", spoken_text: "a",
                            screen_snapshot: { "items" => [{ "kind" => "table", "locals" => locals }] })
  turn.update_columns(created_at: days.days.ago)
  turn
end

Given("Meera has a turn with a saved table 91 days old and one 89 days old") do
  jarvis_saved_table(@user, 91, 91)
  jarvis_saved_table(@user, 89, 89)
end

Then("the saved table of the 91 day old turn is gone and that of the 89 day old turn is kept") do
  expect(JarvisTurn.where(turn_seq: 91)).to be_none
  expect(JarvisTurn.where(turn_seq: 89).where.not(screen_snapshot: nil).count).to eq(1)
end

Given("Arjun has a turn with a saved table naming {string}") do |text|
  @arjun_turn = jarvis_saved_table(jarvis_user_named("Arjun"), 1, 0, text)
end

When("Arjun opens his own saved turn") do
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(jarvis_turn_path(@arjun_turn))
end

Then("the saved table shows {string} as text and has no img element") do |text|
  expect(page).to have_content(text)
  expect(page).to have_no_css("#jarvis_turn_conversation img")
end

Then("a turn page costs the same number of queries with {int} snapshot as with {int}") do |few, more|
  user = jarvis_user_named("Meera")
  turn = jarvis_saved_table(user, 70, 0)
  (few - 1).times { |i| jarvis_saved_table(user, 71 + i, 0) }
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  first = jarvis_count_queries { visit(jarvis_turn_path(turn)) }
  (more - few).times { |i| jarvis_saved_table(user, 90 + i, 0) }
  second = jarvis_count_queries { visit(jarvis_turn_path(turn)) }
  expect(second).to eq(first)
end

Then("the saved comparison lists {string}") do |text|
  within("#jarvis_turn_screen [data-jarvis-snapshot='pivot']") { expect(page).to have_css("td", text: text) }
end

Then("the saved tiles show {string}") do |text|
  within("#jarvis_turn_screen [data-jarvis-snapshot='tiles']") { expect(page).to have_text(text) }
end
