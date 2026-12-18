# frozen_string_literal: true

# Browser steps of features/ai/jarvis/jarvis_stage.feature (H411, E423) and the declared-tools check of X411. Helpers of the panel steps
# (jarvis_panel_steps.rb) and the deck steps (jdk_write) are reused.

Then("the stage has no sidebar and offers a full screen button") do
  expect(page).to have_no_css(".left-sidebar", visible: :visible)
  expect(page).to have_css("#{JARVIS_PANEL} button[aria-label='Full screen']")
end

Then("the stage captions are at least {int} pixels tall") do |pixels|
  size = page.evaluate_script("parseFloat(getComputedStyle(document.querySelector('#{JARVIS_PANEL} .jv-caption')).fontSize)")
  expect(size).to be >= pixels
end

When("{word} presses Start on the stage") do |_who|
  within(JARVIS_PANEL) { click_button("Start Jarvis") }
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state]:not([data-jarvis-state='off']):not([data-jarvis-state='connecting'])", wait: 10)
end

# The answers of the sitting, written where the lookup tools write them: four calls with their amounts
When("{word}'s sitting holds the lookup {string} of four capital calls") do |_who, call_ref|
  rows = { "Call 1" => 10, "Call 2" => 12, "Call 3" => 15, "Call 4" => 9 }.map { |name, crore| { "capital_call" => name, "called" => "₹#{crore},00,00,000.00" } }
  jdk_write(jarvis_session_of(@user), call_ref, rows, tool: "list_capital_calls")
end

When("{word} types {string} in the stage question box") do |_who, text|
  page.execute_script("document.querySelector('#{JARVIS_PANEL}').closest('.jarvis-stage').classList.add('is-typing')")
  box = find("#{JARVIS_PANEL} [data-jarvis-target='question']")
  box.set(text)
  box.send_keys(:enter)
end

Then("the stage shows a chart and no table and no history") do
  expect(jarvis_panel).to have_css("[data-jarvis-target='chart'] canvas", wait: 15)
  expect(jarvis_panel).to have_no_css("[data-jarvis-target='answer'] table")
  expect(jarvis_panel).to have_no_css("[data-jarvis-target='history'] details")
end

# X411 — the stage declares neither ghost tool, and the runner refuses a forged call anyway
Then("the stage session is not offered navigate_to or highlight") do
  names = JarvisToolDeclarations.for(user: User.find(@user.id), entity: Entity.find(@user.entity_id), surface: "stage").pluck(:name)
  expect(names & %w[navigate_to highlight]).to be_empty
  expect(names).to include("read_briefing", "show_chart")
end

Then("a navigate_to call on the stage session is refused with {string}") do |message|
  session = JarvisSession.where(user_id: @user.id, surface: "stage").order(:id).last
  # The surface is checked first, so any id will do: nothing is looked up
  jarvis_tool_call(session, "nav_stage", "navigate_to", { "type" => "fund", "id" => 1 })
  expect(@jarvis_json.to_json).to include(message)
  expect(@jarvis_json["navigate"]).to be_blank
end
