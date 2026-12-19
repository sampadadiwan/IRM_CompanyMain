# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_ghost_navigation.feature and the navigation rows of features/security/jarvis_wow_isolation.feature
# (add-jarvis-wow phase 5): the floating window carried across Turbo visits, navigate_to, highlight, resume after a full page load.
# The browser runs the real panel script against the scripted Gemini stand-in; nothing reaches Google.

module JarvisGhostSteps
  def jarvis_ghost_session = JarvisSession.where(user_id: @user.id).order(:id).last

  # What the model would have been told for the last tool call and whether the page was asked to act
  def jarvis_ring_selector(key) = "[data-jarvis-key='#{key}']"

  # A link on the page for Turbo to follow, so the visit is a real click that Turbo intercepts (the app's own links live in closed cards)
  def jarvis_click_link_to(path)
    page.execute_script(<<~JS)
      const link = document.createElement('a'); link.href = '#{path}'; link.id = 'jv-test-link'; link.textContent = 'go'; link.style.cssText = 'position:fixed;top:0;right:0;z-index:99999;background:#fff'
      document.body.appendChild(link)
    JS
    find("#jv-test-link").click
  end
end

World(JarvisGhostSteps)

# ═══ In the browser ═══

Given("Meera has Jarvis listening on the page of the capital call {string}") do |_name|
  visit("/capital_calls/#{@call4.id}")
  wait_for_page_to_settle
  jarvis_playwright { |pw| pw.keyboard.press("Alt+KeyJ") }
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
  @jarvis_session_before = jarvis_ghost_session.id
  page.execute_script("window.__jarvisFake.marker = 'same-client'")
end

Given("Meera has Jarvis listening on the capital calls list") do
  visit("/capital_calls")
  wait_for_page_to_settle
  jarvis_playwright { |pw| pw.keyboard.press("Alt+KeyJ") }
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
  @jarvis_session_before = jarvis_ghost_session.id
  page.execute_script("window.__jarvisFake.marker = 'same-client'")
end

When("Meera clicks the link to the fund {string}") do |_name|
  jarvis_click_link_to("/funds/#{@fund2.id}")
end

# navigate_to opens a new tab on every surface; this page stays where it was
Then("a new tab opens the page of the capital call {string}") do |_name|
  deadline = Time.current + 10
  sleep 0.2 while page.windows.size < 2 && Time.current < deadline
  expect(page.windows.size).to eq(2)
  new_tab = page.windows.last
  within_window(new_tab) { expect(page).to have_current_path("/capital_calls/#{@call4.id}", wait: 10) }
  new_tab.close
end

Then("the browser is still on the capital calls list") do
  expect(page).to have_current_path(%r{\A/capital_calls(\?|\z)})
end

# A popup blocker: window.open answers null, as a blocked one does
Given("the browser blocks new tabs") do
  page.execute_script("window.open = function () { return null }")
end

Then("the Jarvis window shows a link {string} to the capital call {string}") do |text, _name|
  link = find("#{JARVIS_PANEL} a[data-jarvis-open-link]", text: text, wait: 10)
  expect(link[:href]).to end_with("/capital_calls/#{@call4.id}")
  expect(link[:target]).to eq("_blank")
end

Then("Jarvis is still the same sitting") do
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
  expect(page.evaluate_script("window.__jarvisFake && window.__jarvisFake.marker")).to eq("same-client")
  expect(jarvis_ghost_session.id).to eq(@jarvis_session_before)
  expect(JarvisSession.where(user_id: @user.id).count).to eq(1)
end

Then("Jarvis knows the page is the fund {string}") do |name|
  eventually do
    ref = JarvisPageContext.current(jarvis_ghost_session)
    expect(ref&.label).to eq(name)
    expect(ref.type).to eq("Fund")
  end
end

Then("the {string} card is ringed") do |key|
  expect(page).to have_css("#{jarvis_ring_selector(key)}.jv-ring", wait: 10)
end

Then("the {string} card is no longer ringed") do |key|
  expect(page).to have_no_css("#{jarvis_ring_selector(key)}.jv-ring", wait: 8)
end

When("the page is loaded again in full") do
  visit(page.current_path)
  wait_for_page_to_settle
end

Then("Jarvis is off and offers {string}") do |label|
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='off']", wait: 10)
  expect(page).to have_button(label, wait: 10)
end

Then("Jarvis does not offer {string}") do |label|
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='off']", wait: 10)
  expect(page).to have_no_button(label)
end

Then("the Jarvis session is still open on the server") do
  expect(JarvisSession.find(@jarvis_session_before)).to be_open
end

When("Meera clicks {string} in the Jarvis window") do |label|
  within(JARVIS_PANEL) { click_button(label) }
end

Then("Jarvis carries on in the same session after {int} reconnect") do |count|
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
  expect(jarvis_ghost_session.id).to eq(@jarvis_session_before)
  expect(JarvisLimits.redis.get("jarvis:reconnects:#{@jarvis_session_before}").to_i).to eq(count)
end

When("the saved resume offer is {int} minutes old") do |minutes|
  page.execute_script(<<~JS)
    const saved = JSON.parse(sessionStorage.getItem('jarvis:resume'))
    saved.at = Date.now() - #{minutes} * 60000
    sessionStorage.setItem('jarvis:resume', JSON.stringify(saved))
  JS
end

# ═══ Direct requests (text harness) ═══

Given("Meera has started Jarvis from the floating window on the page of her call {string}") do |_name|
  jarvis_start!(page: { page_type: "CapitalCall", page_id: @call4.id, page_path: "/capital_calls/#{@call4.id}", page_label: "Call 4", surface: "floating" })
  expect(@jarvis_status).to eq(201)
end

Given("Meera has started Jarvis from the floating window on the page of the fund {string}") do |_name|
  jarvis_start!(page: { page_type: "Fund", page_id: @fund2.id, page_path: "/funds/#{@fund2.id}", page_label: "Fund II", surface: "floating" })
  expect(@jarvis_status).to eq(201)
end

Given("Demo Capital also has the capital call {string}, never looked up") do |name|
  @call9 = jarvis_call(@fund2, name)
end

When("Meera's session looks up the capital calls as {string}") do |ref|
  jarvis_tool_call(jarvis_ghost_session, ref, "list_capital_calls", { "limit" => 20 })
  expect(@jarvis_status).to eq(200)
end

# The fund list as an earlier lookup left it in the session's result cache (the page limit would narrow a live list_funds call)
When("Meera's session looks up the funds as {string}") do |ref|
  rows = [{ "id" => @fund2.id, "name" => "Fund II" }]
  JarvisResultCache.write(jarvis_ghost_session, ref, { tool: "list_funds", args: {}, columns: %w[id name], rows: rows, total: 1, fetched_at: Time.current.iso8601 })
end

When("Gemini calls navigate_to for the capital call {string}") do |name|
  call = name == "Call 9" ? @call9 : @call4
  jarvis_tool_call(jarvis_ghost_session, "nav_1", "navigate_to", { "type" => "capital_call", "id" => call.id })
end

When("Gemini calls navigate_to for the fund {string}") do |_name|
  jarvis_tool_call(jarvis_ghost_session, "nav_2", "navigate_to", { "type" => "fund", "id" => @fund2.id })
end

When("Gemini calls navigate_to for a document") do
  jarvis_tool_call(jarvis_ghost_session, "nav_3", "navigate_to", { "type" => "document", "id" => 1 })
end

When("Gemini calls highlight with {string}") do |key|
  jarvis_tool_call(jarvis_ghost_session, "hl_#{key.hash.abs}", "highlight", { "key" => key })
end

When("Meera's access to the fund {string} is removed") do |_name|
  # The record is looked up again as the user (McpRecordLookup): from now on Fund II is not in her Pundit scope
  allow(McpRecordLookup).to receive(:find).and_wrap_original do |original, user, type, id|
    type == "Fund" ? [nil, "Fund #{id} not found or access denied"] : original.call(user, type, id)
  end
end

When("Meera asks Jarvis to resume her session") do
  jarvis_request(:post, "/jarvis_sessions/#{jarvis_ghost_session.id}/reconnect", { resume: 1 })
end

Then("the model hears a path to {string}") do |_name|
  expect(@jarvis_json["navigate"]).to eq("/capital_calls/#{@call4.id}")
end

Then("nothing is opened") do
  expect(@jarvis_json).not_to have_key("navigate")
end

Then("nothing is ringed") do
  expect(@jarvis_json).not_to have_key("highlight")
end

Then("the {string} pill reads {string}") do |_pill, text|
  expect(page).to have_css("#{JARVIS_PANEL} .aic-page-ref-chip", text: text, wait: 10)
end

Then("Jarvis limits lookups to the fund {string}") do |_name|
  eventually do
    scope = jarvis_ghost_session.reload.page_scope
    expect(scope).to include("type" => "Fund", "id" => @fund2.id, "on" => true)
  end
end

# E452–E454 — the window's own controls. The answer is put on the screen as the panel draws one (an element in the answer slot and a
# card in the deep slot), so the check is that a NEW sitting clears them, whatever drew them
When("Meera clicks the close button of the Jarvis window") do
  find("#{JARVIS_PANEL} [data-testid='jarvis-close']").click
end

When("Meera clicks the {string} button of the Jarvis window") do |label|
  find("#{JARVIS_PANEL} button[aria-label='#{label}']").click
end

Given("the Jarvis screen shows an answer from this conversation") do
  page.execute_script(<<~JS)
    const panel = document.querySelector("#{JARVIS_PANEL}")
    panel.querySelector("[data-jarvis-target='answer']").innerHTML = "<p data-old-sitting>Old answer</p>"
    panel.querySelector("[data-jarvis-target='deep']").innerHTML = "<div data-old-sitting>Old review card</div>"
  JS
  expect(page).to have_css("#{JARVIS_PANEL} [data-old-sitting]", count: 2)
end

Then("the Jarvis screen shows nothing from the last conversation") do
  expect(page).to have_no_css("#{JARVIS_PANEL} [data-old-sitting]", wait: 10)
end

