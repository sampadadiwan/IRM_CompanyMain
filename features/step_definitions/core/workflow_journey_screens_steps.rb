# Step definitions for workflow_journey_screens.feature: the journey card, the full workflow page
# and the workflow list telling the same story, and the Immediate Actions confirm popups.
# Records are found with find_workflowable! (workflow_instance_steps.rb).

# ── Setup ─────────────────────────────────────────────────────────────────────

# Leaves no one for the reminder job to fall back on (J4): every step's owner is someone who has left,
# and the record has no creator (its create audit is removed), so owners_for resolves to nobody.
Given("nobody is left to remind about the {word} {string}") do |type, obj_name|
  record = find_workflowable!(type, obj_name)
  gone = FactoryBot.create(:user, entity: @entity)
  gone.update_columns(active: false)
  record.workflow_instances.last.workflow_template.workflow_steps.update_all(owner_user_id: gone.id)
  record.audits.where(action: "create").delete_all
end

# ── Journey card ──────────────────────────────────────────────────────────────

Then("the journey step chip reads {string}") do |text|
  expect(page).to have_css("#journey_step_position", text:)
end

# The card's View button opens the workflow page in a new tab; carry on in that tab
When("I open the journey's workflow page from the journey card") do
  card = find("[id$='_journey_card']")
  new_window = window_opened_by { card.click_link("View") }
  switch_to_window(new_window)
  expect(page).to have_css(".breadcrumb-item.active", text: "Workflow")
end

When("I click {string} on the journey card") do |label|
  within("[id$='_journey_card']") { click_on(label) }
end

# ── Workflow page ─────────────────────────────────────────────────────────────

# One step card of the flow diagram, by the step's name
def workflow_step_card(name)
  find(".wffd-step-wrap", text: name, match: :first)
end

Then("the workflow step {string} shows {string}") do |name, text|
  expect(workflow_step_card(name)).to have_content(text)
end

Then("the workflow step {string} does not show {string}") do |name, text|
  expect(workflow_step_card(name)).to have_no_content(text)
end

Then("the workflow page notes nobody is reminded about {string}") do |what|
  expect(page).to have_css("#journey_no_owner_note", count: 1, text: "Nobody is reminded about #{what}")
end

Then("no step on the workflow page says {string}") do |text|
  expect(page).to have_no_css(".wffd-step-wrap", text:)
end

Then("the workflow page has no note about steps nobody is reminded about") do
  expect(page).to have_no_css("#journey_no_owner_note")
end

When("I click {string} on the workflow page") do |label|
  click_on(label)
end

# ── Confirm popup ─────────────────────────────────────────────────────────────

Then("I should not see {string} in the confirmation dialog") do |text|
  within("#confirmModal.show", wait: 3) { expect(page).to have_no_content(text) }
end

When("I proceed in the confirmation dialog") do
  within("#confirmModal.show", wait: 3) { click_on("Proceed") }
end

# ── Workflow list ─────────────────────────────────────────────────────────────

Then("the workflow list shows {string} with type {string} and current task {string}") do |object, type, task|
  row = find("tr", text: object)
  expect(row).to have_content(type)
  expect(row).to have_content(task)
end
