# frozen_string_literal: true

# Steps for jarvis_figure_check.feature and jarvis_turn_timings.feature (add-jarvis-console Phase 5): a turn report is posted directly
# (the text harness), the lookups it was about are written as the tools write them.

Given("Meera's turn {int} had a lookup {string} with the figures {string}") do |turn, call_ref, figures|
  session = jarvis_session_of(@user)
  numbers = figures.split(",").map { |figure| figure.delete(" _").to_f }
  JarvisLookup.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: turn, call_ref:,
                       tool_name: "list_capital_remittances", outcome: "ok", row_count: 7, figures: numbers)
end

When("the browser reports turn {int} spoken {string}") do |turn, spoken|
  jarvis_json_post("/jarvis_sessions/#{jarvis_session_of(@user).id}/turns", { turn_seq: turn, heard_text: "how much", spoken_text: spoken })
end

When("the browser reports turn {int} with:") do |turn, json|
  jarvis_json_post("/jarvis_sessions/#{jarvis_session_of(@user).id}/turns", JSON.parse(json).merge("turn_seq" => turn))
end

Then("Meera's turn {int} has the figure check {string}") do |turn, check|
  expect(JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn).figure_check).to eq(check)
end

Then("the figure note of turn {int} for {string} is matched to {int}") do |turn, phrase, matched|
  notes = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn).figure_notes
  note = notes.detect { |entry| entry["phrase"] == phrase } || raise("no note for #{phrase}: #{notes.inspect}")
  expect([note["ok"], note["matched"].to_i, note["hedged"]]).to eq([true, matched, true])
end

Then("the figure note of turn {int} for {string} is hedged {string} and found {string}") do |turn, phrase, hedged, found|
  notes = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn).figure_notes
  note = notes.detect { |entry| entry["phrase"] == phrase } || raise("no note for #{phrase}: #{notes.inspect}")
  expect([note["hedged"].to_s, note["ok"].to_s]).to eq([hedged, found])
end

Then("Meera's turn {int} has no figure notes") do |turn|
  expect(JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn).figure_notes).to be_nil
end

Then("Meera's turn {int} was stored with the timings {int}, {int}, {int} and the first word at {int}") do |turn, first, tools, after, word|
  record = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect([record.first_tool_ms, record.tools_ms, record.after_tools_ms, record.first_word_ms]).to eq([first, tools, after, word])
end

Then("Meera's turn {int} has no tool timings and the first word at {int}") do |turn, word|
  record = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect([record.first_tool_ms, record.tools_ms, record.after_tools_ms, record.first_word_ms]).to eq([nil, nil, nil, word])
end

Then("Meera's turn {int} is a {string} turn with no timings except the first word") do |turn, mode|
  record = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect([record.input_mode, record.first_tool_ms, record.tools_ms, record.after_tools_ms]).to eq([mode, nil, nil, nil])
end

Then("Meera's session started under house rules version {int} and her turn {int} is a {string} turn") do |version, turn, mode|
  session = jarvis_session_of(@user)
  record = JarvisTurn.find_by!(jarvis_session_id: session.id, turn_seq: turn)
  expect([session.reload.house_rules_version, record.input_mode, record.heard_text]).to eq([version, mode, "how much is outstanding"])
end

Given("Meera's session started under house rules version {int}") do |version|
  jarvis_session_of(@user).update_columns(house_rules_version: version)
end

Then("no turn was stored") do
  expect(JarvisTurn.count).to eq(0)
end

Then("the lookup {string} recorded a server time and the size of what the model was sent") do |call_ref|
  lookup = JarvisLookup.find_by!(call_ref:)
  expect(lookup.server_ms).to be_positive
  expect(lookup.for_model_bytes).to eq(@jarvis_json["for_model"].to_json.bytesize)
end

Then("Meera's turn {int} kept the server's notes, not {string}") do |turn, forged|
  record = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect(record.figure_notes.to_json).not_to include(forged)
  expect(jarvis_session_of(@user).reload.house_rules_version).to be_nil
  expect(JarvisLookup.where(server_ms: 999_999)).to be_none
end
