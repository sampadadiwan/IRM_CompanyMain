# frozen_string_literal: true

# Steps for the Jarvis note / summary skill (features/ai/jarvis/jarvis_review_note.feature). Builds on the review steps: the fake Flash writer, the
# review reads (jr_review, jr_finding), and the lookups cached by jarvis_cache_lookup. Gemini is never called.

# A lookup the cache holds only part of: `total` rows were found, the table's rows are the ones kept
Given("Meera's lookup {string} of {string} kept these rows out of {int}:") do |call_ref, tool, total, table|
  rows = table.hashes.map { |row| row.transform_values { |value| value.empty? ? nil : value } }
  JarvisResultCache.write(jv_session, call_ref, { tool: tool, args: {}, columns: rows.first.keys, rows: rows, total: total, fetched_at: Time.current.iso8601 })
end

# The default faithful writer, plus the title a note has
Given("Gemini Flash writes a note titled {string} that follows the flags") do |title|
  jr_install_writer!
  jr_tweaks << ->(reply) { reply["title"] = title }
end

When("Meera asks Jarvis for a note on {string} for {string}") do |about, audience|
  jv_tool("write_note", { about: about, audience: audience })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the kind {string}") do |kind|
  jv_tool("start_review", { kind: kind, id: 1 })
  @jr_told = @jarvis_json["for_model"]
end

def jn_note = jr_review["note"]

# Where the card text for Copy lives (the hidden source the clipboard controller reads)
def jn_copy_text = page.find("[data-clipboard-target='source']", visible: :all).text(:all)

Then("the note is a draft titled {string}") do |title|
  expect(jn_note).to include("title" => title, "draft" => true)
end

Then("the note's data line is {string}") { |line| expect(jn_note["data_as_of"]).to eq(line) }

Then("the note has the sections {string}") do |titles|
  expect(jr_review["sections"].pluck("title")).to eq(titles.split(", "))
end

Given("Gemini Flash adds the next step {string}") do |text|
  jr_install_writer! unless @jr_chat
  jr_tweaks << ->(reply) { reply["next_steps"] = [text] }
end

Then("the note has no next steps") { expect(jr_review["next_steps"]).to be_empty }

Then("the review next step {string} is {string}") do |fragment, state|
  item = jr_review["next_steps"].find { |step| step["text"].include?(fragment) }
  expect(item).to be_present
  expect(item["state"]).to eq(state)
end

Then("the note used {int} answers") { |count| expect(jn_note["used"].size).to eq(count) }

Then("the note has one flag saying {string}") do |text|
  expect(jr_review["flags"].count { |f| f["text"].include?(text) }).to eq(1)
end

Then("the page of the review says {int} paragraph is left out of Copy") do |count|
  expect(page).to have_css("[data-note-left-out]", text: "#{count} paragraph marked")
end

Then("the note page lists the answer used {string}") do |text|
  expect(page).to have_css(".jv-note-used", text: text)
end

Then("the note has no flag saying {string}") do |text|
  expect(jr_review["flags"].pluck("text").grep(/#{Regexp.escape(text)}/)).to be_empty
end

Then("the note's flag in {string} saying {string} is {string}") do |section, text, severity|
  flag = jr_review["flags"].find { |f| f["section"] == section && f["text"].include?(text) }
  expect(flag).to be_present, jr_review["flags"].map { |f| "#{f['section']}/#{f['severity']}: #{f['text']}" }.inspect
  expect(flag["severity"]).to eq(severity)
end

Then("the note's title is {string} because the writer's title held a figure no fact backs") do |title|
  expect(jn_note["title"]).to eq(title)
end

Then("the note's spoken line is {string}") { |line| expect(jr_review["spoken"]).to eq(line) }

Then("the note page shows the draft mark, Copy and Print") do
  expect(page).to have_css("[data-note-draft]", text: "Draft — check before sending")
  expect(page).to have_button("Copy")
  expect(page).to have_button("Print")
  expect(page).to have_css(".jv-note-title")
end

Then("the note page shows the data line {string}") do |text|
  expect(page).to have_css(".jv-note-asof", text: text)
end

Then("the text Copy takes contains {string}") { |text| expect(jn_copy_text).to include(text) }

Then("the text Copy takes does not contain {string}") { |text| expect(jn_copy_text).not_to include(text) }

Then("the note writer's data is for {string}") do |audience|
  expect(jr_writer_data["audience"]).to eq(audience)
end

Then("the note writer's brief forbids promises and recommendations") do
  expect(@jr_chat.instructions).to include("Never recommend any investment decision").and include("Make no promise and no forecast")
end

Then("the note writer was not given the word {string}") { |text| expect(@jr_chat.prompt).not_to include(text) }

Then("the note is written from {int} of {int} answers") do |used, held|
  facts = jr_review["facts"].to_h { |fact| [fact["label"], fact["value"]] }
  expect(facts["Answers this note is written from"]).to eq(used)
  expect(facts["Answers held"] || used).to eq(held)
end

module JarvisReviewSteps
  def jr_writer_data = JSON.parse(@jr_chat.prompt[/<<<DATA\n(.*)\nDATA>>>/m, 1])
end
