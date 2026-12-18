# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_panel.feature: the real panel script in a real (headless) browser, with the scripted
# Gemini stand-in (app/javascript/jarvis_test/fake_live_client.js). The Gemini token call is the WebMock stub of jarvis_steps.rb.
JARVIS_PANEL = "#jarvis-panel"

module JarvisPanelSteps
  def jarvis_panel = find(JARVIS_PANEL)

  # Playwright's own keyboard and mouse, so the browser sees real key and pointer events
  def jarvis_playwright(&) = page.driver.with_playwright_page(&)

  def jarvis_hold_mic_button
    box = find("#{JARVIS_PANEL} [data-jarvis-target='talk']").native.bounding_box
    jarvis_playwright do |pw|
      pw.mouse.move(box["x"] + (box["width"] / 2), box["y"] + (box["height"] / 2))
      pw.mouse.down
      yield if block_given?
      pw.mouse.up
    end
  end
end

World(JarvisPanelSteps)

Given("Meera opens the dashboard") do
  visit("/")
  wait_for_page_to_settle
end

Given("Meera starts Jarvis in the panel") do
  within(JARVIS_PANEL) { click_button("Start Jarvis") }
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
end

Given("the fake Gemini will reply:") do |json|
  script = jarvis_fill(json)
  page.execute_script("window.__jarvisFakeScript = #{script}")
end

When("Meera holds the mic button and lets go") do
  jarvis_hold_mic_button
end

When("Meera holds Space with focus on the page and lets go") do
  find("body").click(x: 5, y: 5)
  jarvis_playwright do |pw|
    pw.keyboard.down("Space")
    expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='hearing']", wait: 5)
    pw.keyboard.up("Space")
  end
end

When("Meera presses Space in the dashboard's search box") do
  @jarvis_search = find("input[type='search'], input[name='query'], input[name='q'], input[type='text']:not([readonly])", match: :first, visible: true)
  @jarvis_search.click
  jarvis_playwright do |pw|
    pw.keyboard.down("Space")
    pw.keyboard.up("Space")
  end
end

When("Gemini reports an interruption") do
  page.execute_script("window.__jarvisFake.emit({interrupted: true})")
end

When("the connection to Gemini drops") do
  page.execute_script("window.__jarvisFake.emit({drop: true})")
end

When("Meera ends Jarvis in the panel") do
  within(JARVIS_PANEL) { click_button("End") }
end

Then("the search box holds a space") do
  expect(@jarvis_search.value).to eq(" ")
end

Then("the panel state is {string}") do |label|
  expect(jarvis_panel).to have_css("[data-jarvis-target='state']", text: label, exact_text: true, wait: 10)
end

Then("the caption {string} reads {string}") do |who, text|
  caption = jarvis_panel.find(".jv-caption", text: "#{who}:", match: :first)
  expect(caption).to have_text(text, wait: 10)
  # textContent: exactly the words, markup and all
  expect(caption.find("span:last-child").text).to eq(text)
end

Then("the panel table has {int} rows and shows {string}") do |rows, text|
  expect(jarvis_panel).to have_css("[data-jarvis-target='answer'] tbody tr", count: rows, wait: 10)
  expect(jarvis_panel).to have_css("[data-jarvis-target='answer']", text:)
end

Then("the panel has no img, b or script element") do
  expect(page.evaluate_script("document.querySelectorAll('#jarvis-panel img, #jarvis-panel b, #jarvis-panel script').length")).to eq(0)
end

Then("Jarvis recorded turn {int} with the first word timed") do |seq|
  turn = nil
  eventually { turn = JarvisTurn.find_by!(turn_seq: seq) }
  expect(turn.first_word_ms).to be_a(Integer)
  expect(turn.heard_text).to eq("who is late on call four")
  expect(turn.lookups.count).to eq(1) # show_table is a screen call, not a lookup
end

Then("Jarvis recorded turn {int} with the spoken text {string}") do |seq, text|
  turn = nil
  eventually { turn = JarvisTurn.find_by!(turn_seq: seq) }
  expect(turn.spoken_text).to eq(text)
end

Then("the panel says {string}") do |text|
  expect(jarvis_panel).to have_css("[data-jarvis-target='message']", text:, wait: 10)
end

Then("the panel offers {string}") do |label|
  expect(jarvis_panel).to have_button(label, wait: 10)
end

Then("the page has no Jarvis panel") do
  expect(page).to have_no_css(JARVIS_PANEL)
  expect(page).to have_no_content("Start Jarvis")
end

Then("Meera has {int} open Jarvis session") do |count|
  eventually { expect(JarvisSession.where(user_id: @user.id, status: "open").count).to eq(count) }
end
