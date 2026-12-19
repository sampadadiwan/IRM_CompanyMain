# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_console_panel.feature (add-jarvis-console Phase 7). Helpers: jarvis_panel_steps.rb.

def jarvis_question_box = find("#{JARVIS_PANEL} [data-jarvis-target='question']")

# Owner, Dec 19, 2026: a text field with Enter as submit (it was a resizable textarea)
Then("the question box is a one-line text field") do
  expect(jarvis_question_box.tag_name).to eq("input")
  expect(jarvis_question_box[:type]).to eq("text")
end

When("Meera types {string} and presses Enter") do |text|
  box = jarvis_question_box
  box.set(text)
  box.send_keys(:enter)
end

When("Meera types a question of {int} characters and presses Enter") do |count|
  box = jarvis_question_box
  box.set("a" * count)
  box.send_keys(:enter)
end

When("Meera switches Speak answers off") do
  find("#{JARVIS_PANEL} .ios-toggle__label", text: "Speak answers").click
  expect(find("#{JARVIS_PANEL} [data-jarvis-target='speak']", visible: :all)).not_to be_checked
end

When("Meera presses Space in the question box") do
  jarvis_question_box.click
  jarvis_playwright do |pw|
    pw.keyboard.down("Space")
    pw.keyboard.up("Space")
  end
end

Then("the question box holds a space") do
  expect(jarvis_question_box.value).to eq(" ")
end

Then("the fake Gemini received the text {string}") do |text|
  eventually { expect(page.evaluate_script("window.__jarvisFakeTexts || []")).to include(text) }
end

Then("the fake Gemini received no text") do
  expect(page.evaluate_script("window.__jarvisFakeTexts || []")).to eq([])
end

Then("Jarvis recorded turn {int} as a {string} turn") do |seq, mode|
  turn = nil
  eventually { turn = JarvisTurn.find_by!(turn_seq: seq) }
  expect(turn.input_mode).to eq(mode)
end

Then("no audio chunk was played") do
  sleep 0.5
  expect(page.evaluate_script("window.__jarvisPlayedChunks || 0")).to eq(0)
end

Then("{int} audio chunks were played") do |count|
  eventually { expect(page.evaluate_script("window.__jarvisPlayedChunks || 0")).to eq(count) }
end

Then("the panel shows the question error {string}") do |text|
  expect(jarvis_panel).to have_css("[data-jarvis-target='questionError']", text:, wait: 5)
end

Then("the panel shows {int} tiles, a comparison with a Change column and a chart drawn by the chart-renderer controller") do |tiles, *|
  expect(jarvis_panel).to have_css("[data-jarvis-target='tiles'] .card", count: tiles, wait: 15)
  expect(jarvis_panel).to have_css("[data-jarvis-target='answer'] th", text: "Change", wait: 15)
  expect(jarvis_panel).to have_css("[data-jarvis-target='chart'] [data-controller='chart-renderer'] canvas", wait: 15)
end

Then("the panel shows no tiles and no chart, and the earlier table in the history") do
  expect(jarvis_panel).to have_css("[data-jarvis-target='answer'] tbody tr", wait: 15)
  expect(jarvis_panel).to have_no_css("[data-jarvis-target='tiles'] .card")
  expect(jarvis_panel).to have_no_css("[data-jarvis-target='chart'] canvas")
  expect(jarvis_panel).to have_css("[data-jarvis-target='history'] details", wait: 5)
end

When("Meera types {string} in the question box") do |text|
  jarvis_question_box.click
  jarvis_question_box.send_keys(text)
end

Then("the question box holds {string}") do |text|
  expect(jarvis_question_box.value).to eq(text)
end

When("Meera holds Space in the empty question box and lets go") do
  jarvis_question_box.click
  jarvis_playwright do |pw|
    pw.keyboard.down("Space")
    expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='hearing']", wait: 5)
    pw.keyboard.up("Space")
  end
end

Then("the question box is empty") do
  expect(jarvis_question_box.value).to eq("")
end

Then("the question box does not have the cursor") do
  expect(page.evaluate_script("document.activeElement === document.querySelector('#{JARVIS_PANEL} [data-jarvis-target=question]')")).to be(false)
end
