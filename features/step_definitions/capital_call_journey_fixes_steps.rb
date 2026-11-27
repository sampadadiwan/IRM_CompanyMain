# Steps for openspec/changes/capital-call-journey-fixes (business-rules.md): Generate Remittances, the
# reviewed "Create remittances" step, the approve step per viewer and the Notification Sent column.
# Reuses capital_call_journey_steps.rb for the call page, step bar and panel.

def ccjf_remittance_of(investor_number)
  commitment = @fund.capital_commitments.order(:id)[investor_number - 1]
  @capital_call.capital_remittances.find_by(capital_commitment_id: commitment.id)
end

# ── Setup ──────────────────────────────────────────────────────────────────────

Given("the remittance of investor {int} on the call is deleted") do |number|
  remittance = ccjf_remittance_of(number)
  expect(remittance).to be_present
  remittance.destroy!
end

Given("the remittances of investors {string} on the call are deleted") do |numbers|
  numbers.split(",").map(&:to_i).each { |number| step "the remittance of investor #{number} on the call is deleted" }
end

Given("I note the call's remittance amounts") do
  @ccjf_amounts = @capital_call.capital_remittances.pluck(:capital_commitment_id, :call_amount_cents).to_h
end

Given("there is a capital call {string} excluding investor {int}") do |args, number|
  @capital_call = FactoryBot.build(:capital_call, fund: @fund, entity: @fund.entity)
  key_values(@capital_call, args)
  @capital_call.excluded_commitment_ids = [@fund.capital_commitments.order(:id)[number - 1].id]
  result = CapitalCallCreate.call(capital_call: @capital_call)
  expect(result.success?).to be(true), @capital_call.errors.full_messages.inspect
end

Given("investor {int}'s commitment has a zero folio amount") do |number|
  @fund.capital_commitments.order(:id)[number - 1].update_columns(folio_committed_amount_cents: 0)
end

# ── Actions › Generate Remittances ─────────────────────────────────────────────

When("I open the call's Actions menu") do
  visit capital_call_path(@capital_call)
  within("#capital_call_#{@capital_call.id}_actions") { click_on("Actions") }
end

Then("the Actions menu should offer Generate Remittances") do
  expect(page).to have_css("#capital_call_generate_remittances_btn", visible: :all)
end

Then("the Actions menu should not offer Generate Remittances") do
  expect(page).to have_css("#capital_call_#{@capital_call.id}_actions")
  expect(page).not_to have_css("#capital_call_generate_remittances_btn", visible: :all)
end

# The confirm popup shows the button's data-msg (confirm_controller.js), so the text is read from there
Then("the Generate Remittances confirmation should read {string}") do |text|
  expect(find("#capital_call_generate_remittances_btn", visible: :all)["data-msg"]).to eq(text)
end

# With JavaScript: the real confirm popup, then Proceed
When("I generate the missing remittances from the Actions menu") do
  step "I open the call's Actions menu"
  find("#capital_call_generate_remittances_btn").click
  within("#confirmModal") { click_on("Proceed") }
  expect(page).to have_text("Generating remittances")
end

# Without JavaScript the button submits its own form
When("I click Generate Remittances") do
  find("#capital_call_generate_remittances_btn", visible: :all).click
end

When("Generate Remittances is requested twice") do
  2.times { page.driver.submit :patch, generate_remittances_capital_call_path(@capital_call), {} }
end

When("I request Generate Remittances directly") do
  page.driver.submit :patch, generate_remittances_capital_call_path(@capital_call), {}
end

Then("the confirmation popup should say {string}") do |text|
  within("#confirmModal") { expect(page).to have_text(text) }
end

Then("the call should have {int} remittances") do |count|
  expect(@capital_call.capital_remittances.count).to eq(count)
end

Then("investor {int} should have exactly one remittance on the call") do |number|
  commitment = @fund.capital_commitments.order(:id)[number - 1]
  expect(@capital_call.capital_remittances.where(capital_commitment_id: commitment.id).count).to eq(1)
end

Then("investor {int} should have no remittance on the call") do |number|
  commitment = @fund.capital_commitments.order(:id)[number - 1]
  expect(@capital_call.capital_remittances.where(capital_commitment_id: commitment.id)).not_to exist
end

Then("the noted remittance amounts should be unchanged") do
  current = @capital_call.capital_remittances.where(capital_commitment_id: @ccjf_amounts.keys)
                         .pluck(:capital_commitment_id, :call_amount_cents).to_h
  expect(current).to eq(@ccjf_amounts)
end

Then("I should be told I am not authorised") do
  expect(page).to have_text("Access Denied")
  expect(page).not_to have_text("Generating remittances")
end

# Job notices (ApplicationJob#send_notification) are broadcast from an unsaved UserAlert, so they are
# recorded here as they go out rather than read back from the table
module CcjfAlertSpy
  mattr_accessor :sent, default: []

  def broadcast
    CcjfAlertSpy.sent += [[user_id, message.to_s]]
    super
  end
end
UserAlert.prepend(CcjfAlertSpy) unless UserAlert <= CcjfAlertSpy

Before { CcjfAlertSpy.sent = [] }

Then("my latest alert should say {string}") do |text|
  mine = CcjfAlertSpy.sent.select { |user_id, _| user_id == @user.id }
  expect(mine.last&.last.to_s).to include(text)
end

# ── Reviewing "Create remittances" (business-rules.md §§ 1–2) ──────────────────

def ccjf_instance
  journey_instance(@capital_call)
end

def ccjf_step_result(task)
  instance = ccjf_instance
  instance.step_result(journey_position(instance, task)) || {}
end

# "<me>" in a feature's text stands for the logged-in user's name
def ccjf_text(text)
  text.gsub("<me>", @user.full_name)
end

Given("the remittances of every investor on the call are deleted") do
  @capital_call.capital_remittances.find_each(&:destroy!)
end

# A late commitment: a new investor joins the fund, and the commitment job creates its remittance in the call
Given("a new investor joins the fund with a commitment of {string}") do |args|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor")
  investor = FactoryBot.create(:investor, entity_id: @entity.id, investor_entity_id: investor_entity.id,
                                          investor_name: investor_entity.name)
  commitment = FactoryBot.build(:capital_commitment, fund: @fund, investor:)
  key_values(commitment, args)
  commitment.fund_close = @fund.capital_commitments.where.not(id: commitment.id).pick(:fund_close) || commitment.fund_close
  result = CapitalCommitmentCreate.call(capital_commitment: commitment)
  expect(result.success?).to be(true), commitment.errors.full_messages.inspect
end

# rack_test ignores the Bootstrap collapse, so the reason field is reachable without opening it
When("I mark {string} reviewed with reason {string}") do |_task, reason|
  visit capital_call_path(@capital_call)
  fill_in "journey_review_reason", with: reason
  click_on "Save"
end

When("I mark {string} reviewed with a reason of {int} characters") do |task, length|
  step %(I mark "#{task}" reviewed with reason "#{'R' * length}")
end

# With JavaScript: open the field from the panel's Mark reviewed, then Save (the panel reloads in its frame)
When("I open Mark reviewed in the journey panel and save the reason {string}") do |reason|
  visit capital_call_path(@capital_call)
  find("#journey_review_toggle").click
  fill_in "journey_review_reason", with: reason
  find("#journey_review_save").click
end

When("I send a review of {string} with reason {string} directly") do |task, reason|
  instance = ccjf_instance
  page.driver.submit :post, acknowledge_workflow_instance_path(instance),
                     { step_position: journey_position(instance, task), note: reason }
end

When("I send a review of {string} with a reason of {int} characters directly") do |task, length|
  step %(I send a review of "#{task}" with reason "#{'R' * length}" directly)
end

# The first request's after-commit evaluation is held back, as when a second request is already waiting on the lock
When("a review of {string} with reason {string} is recorded without its evaluation") do |task, reason|
  allow(WorkflowEvaluator).to receive(:call).and_return({ results: [] })
  step %(I send a review of "#{task}" with reason "#{reason}" directly)
  RSpec::Mocks.space.proxy_for(WorkflowEvaluator).reset
end

Given("investor {int}'s commitment is edited") do |number|
  @fund.capital_commitments.order(:id)[number - 1].touch
end

When("the same review of {string} with reason {string} is sent twice") do |task, reason|
  2.times { step %(I send a review of "#{task}" with reason "#{reason}" directly) }
end

Then("the journey panel should offer Mark reviewed") do
  expect(page).to have_css("#journey_review_toggle")
  expect(page).to have_field("journey_review_reason", visible: :all)
end

Then("the journey panel should not offer Mark reviewed") do
  expect(page).to have_css("#journey_panel")
  expect(page).not_to have_css("#journey_review_toggle")
  expect(page).not_to have_field("journey_review_reason", visible: :all)
end

Then("the journey panel should note {string}") do |text|
  expect(page).to have_css("#journey_review_note", text:)
end

Then("the journey panel should have no review note") do
  expect(page).to have_css("#journey_panel")
  expect(page).not_to have_css("#journey_review_note")
end

Then("the {string} step should read {string}") do |task, text|
  expect(ccjf_step_result(task)["message"]).to eq(ccjf_text(text))
end

# The pill's tooltip: Bootstrap renders data-bs-title as HTML, so the message in it must arrive escaped
Then("hovering {string} should read {string}") do |task, text|
  pill = find("#journey_step_bar .journey-step", text: task)
  expect(pill["data-bs-title"]).to include(ERB::Util.html_escape(ccjf_text(text)))
end

Then("the page should not contain the raw markup {string}") do |markup|
  expect(page.html).not_to include(markup)
end

Then("{string} should have {int} active review(s)") do |task, count|
  instance = ccjf_instance
  expect(instance.workflow_actor_responses.active.for_step(journey_position(instance, task)).count).to eq(count)
end

Then("{string} should have {int} archived review(s)") do |task, count|
  instance = ccjf_instance
  expect(instance.workflow_actor_responses.archived.for_step(journey_position(instance, task)).count).to eq(count)
end

Then("I should see the alert {string}") do |text|
  expect(page).to have_text(text)
end

When("the journey tick runs twice") do
  @ccjf_history_count = ccjf_instance.workflow_state_changes.count
  2.times { WorkflowEvaluateJob.perform_now }
end

Then("the journey history should have no new rows") do
  expect(ccjf_instance.workflow_state_changes.count).to eq(@ccjf_history_count)
end

Given("the journey was last evaluated before the release") do
  instance = ccjf_instance
  results = instance.step_results.transform_values { |r| r.except("reviewable", "review_note", "approval_step") }
  instance.update_columns(step_results: results)
end

When("I open the step popup of {string}") do |task|
  instance = ccjf_instance
  visit step_info_workflow_instance_path(instance, position: journey_position(instance, task))
end

When("I change the call date") do
  travel 1.second
  @capital_call.reload.call_date = @capital_call.call_date + 1.day
  result = CapitalCallUpdate.call(capital_call: @capital_call, current_user: @user)
  expect(result.success?).to be(true), @capital_call.errors.full_messages.inspect
end

When("I recompute the call and one remittance fails") do
  travel 1.second
  failing_id = @capital_call.capital_remittances.order(:id).pick(:id)
  allow(CapitalRemittanceUpdate).to receive(:call).and_wrap_original do |original, **kwargs|
    raise "Recompute failed for this remittance" if kwargs[:capital_remittance].id == failing_id

    original.call(**kwargs)
  end
  CapitalRemittancesRecomputeFeesJob.perform_now(@capital_call.id, @user.id)
end

Given("time stands still") do
  freeze_time
end

When("I review {string} with reason {string} now") do |task, reason|
  instance = ccjf_instance
  result = WorkflowAcknowledge.call(instance:, step_position: journey_position(instance, task), user: @user, note: reason)
  expect(result.success?).to be(true), result[:errors].inspect
end

Then("the panel action {string} should be shown") do |label|
  expect(page).to have_css("#journey_action", text: label)
end

# Query budget for the call page with its journey panel (design › Performance): counted with a fresh page
Then("opening the call page runs at most {int} database queries") do |budget|
  path = capital_call_path(@capital_call)
  count = 0
  counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { visit path }
  puts "call page queries: #{count}"
  expect(count).to be <= budget, "call page: #{count} queries, budget #{budget}"
end

# ── Security (business-rules.md § 6), with the maker-checker cast (maker_checker_steps.rb) ──────────

Given("the capital call journeys of {string} are seeded") do |firm|
  CapitalCallJourneySetup.call(entity: mc_firm(firm))
end

Given("a remittance of the call {string} is deleted") do |call|
  mc_call(call).capital_remittances.order(:id).first.destroy!
  WorkflowEvaluator.for(mc_call(call).reload, cause: :progress)
end

When("{string} sends a review of {string} on the call {string} directly") do |name, task, call|
  instance = journey_instance(mc_call(call))
  mc_request(name, :post, acknowledge_workflow_instance_path(instance),
             params: { step_position: journey_position(instance, task), note: "Not in this call" })
end

When("{string} sends Generate Remittances for the call {string} directly") do |name, call|
  @ccjf_remittance_count = mc_call(call).capital_remittances.count
  mc_request(name, :patch, generate_remittances_capital_call_path(mc_call(call)))
end

Then("{string} of the call {string} has no review") do |task, call|
  instance = journey_instance(mc_call(call))
  expect(instance.workflow_actor_responses.for_step(journey_position(instance, task))).not_to exist
end

Then("no remittance was created on the call {string}") do |call|
  expect(mc_call(call).capital_remittances.count).to eq(@ccjf_remittance_count)
end

# ── The approve step per viewer (business-rules.md § 4), with the maker-checker cast ──────────────

Given("the capital distribution journeys of {string} are seeded") do |firm|
  CapitalDistributionJourneySetup.call(entity: mc_firm(firm))
end

# Notices switched off, so the notice and review tasks are n/a and the journey reaches its approve step
Given("the call {string} doesn't send notices") do |call|
  mc_call(call).update_columns(send_call_notice_flag: false)
end

Then("the journey of the call {string} is on {string}") do |call, task|
  record = mc_call(call)
  WorkflowEvaluator.for(record, cause: :progress)
  instance = journey_instance(record)
  expect(instance.current_step_position).to eq(journey_position(instance, task)), instance.step_results.inspect
end

Then("the journey of the distribution {string} is on {string}") do |title, task|
  record = mc_distribution(title)
  WorkflowEvaluator.for(record, cause: :progress)
  instance = journey_instance(record)
  expect(instance.current_step_position).to eq(journey_position(instance, task)), instance.step_results.inspect
end

Then("the journey panel shows Approve that clicks {string}") do |control|
  link = mc_page.find("#journey_action", text: "Approve")
  expect(link["data-journey-action-control-value"]).to eq(control)
end

Then("the journey panel shows a greyed Approve saying {string}") do |text|
  wrapper = mc_page.find("#journey_approve_disabled")
  expect(wrapper["data-bs-title"].squish).to include(text)
  expect(wrapper).to have_css("button[disabled][aria-disabled='true']", text: "Approve")
  expect(mc_page).not_to have_css("#journey_action")
end

Then("the journey panel shows a greyed Approve with the Actions menu's reason for {string}") do |call|
  step %(the journey panel shows a greyed Approve saying "#{ApplicationController.helpers.maker_checker_approve_disabled_reason(mc_call(call))}")
end

Then("the journey panel shows a greyed Approve with the Actions menu's reason for the distribution {string}") do |title|
  step %(the journey panel shows a greyed Approve saying "#{ApplicationController.helpers.maker_checker_approve_disabled_reason(mc_distribution(title))}")
end

Then("the journey panel shows Request approval for the call {string}") do |call|
  form = mc_page.find("form:has(#journey_request_approval)")
  expect(form[:action]).to eq("/capital_calls/#{mc_call(call).id}/request_approval")
end

Then("the journey panel shows no Request approval") do
  expect(mc_page).not_to have_css("#journey_request_approval")
end

Then("the journey panel shows no approve control") do
  expect(mc_page).to have_css("#journey_message")
  %w[#journey_action #journey_approve_disabled #journey_request_approval].each { |css| expect(mc_page).not_to have_css(css) }
end

Then("the journey panel says {string}") do |text|
  expect(mc_page).to have_css("#journey_message", text:)
end

When("{string} requests approval of the call {string} from the panel") do |name, call|
  mc_request(name, :post, "/capital_calls/#{mc_call(call).id}/request_approval")
end

Then("the journey panel action is {string} clicking {string}") do |label, control|
  link = mc_page.find("#journey_action", text: label)
  expect(link["data-journey-action-control-value"]).to eq(control)
end

Then("the journey panel shows no approve control except Request approval") do
  expect(mc_page).not_to have_css("#journey_action")
  expect(mc_page).not_to have_css("#journey_approve_disabled")
  expect(mc_page).to have_css("#journey_request_approval")
end

Then("the greyed Approve is not inside a form") do
  button = mc_page.find("#journey_approve_disabled button")
  expect(button[:type]).to eq("button")
  expect(mc_page).not_to have_css("form #journey_approve_disabled")
end

# The distribution's Review custom notification and Check preview, confirmed by Ravi, so its journey reaches approval
Given("the review tasks of the distribution {string} are marked reviewed") do |title|
  record = mc_distribution(title)
  2.times do
    WorkflowEvaluator.for(record, cause: :progress)
    instance = journey_instance(record)
    step_data = instance.current_step_data
    break unless step_data && step_data[:kind].to_s == "acknowledge"

    result = WorkflowAcknowledge.call(instance:, step_position: instance.current_step_position, user: mc_user("Ravi"))
    expect(result.success?).to be(true), result[:errors].inspect
  end
end

# ── Notification Sent column (business-rules.md § 5) ──────────────────────────

Given("the remittances of investors {string} on the call were sent the notice") do |numbers|
  numbers.split(",").map(&:to_i).each { |number| ccjf_remittance_of(number).update_column(:notification_sent, true) }
end

When("I open the call's remittances list") do
  visit capital_remittances_path(capital_call_id: @capital_call.id)
  expect(page).to have_css("table#capital_remittances")
end

When("I open the call's remittances list sorted by {string} {string}") do |key, direction|
  visit capital_remittances_path(capital_call_id: @capital_call.id, q: { s: "#{key} #{direction}" })
  expect(page).to have_css("table#capital_remittances")
end

def ccjf_column_values(label)
  headings = all("table#capital_remittances thead th", visible: :all).map { |th| th.text(:all).gsub(/[▲▼]/, "").squish }
  index = headings.index(label)
  raise "No #{label} column in #{headings.inspect}" unless index

  all("table#capital_remittances tbody tr", visible: :all).map { |tr| tr.all("td", visible: :all)[index]&.text(:all).to_s.squish }
end

Then("the {string} column should show {int} {string} and {int} {string}") do |label, yes_count, yes, no_count, no|
  values = ccjf_column_values(label)
  expect([values.count(yes), values.count(no)]).to eq([yes_count, no_count]), values.inspect
end

Then("the {string} column should read {string} from the top") do |label, expected|
  expect(ccjf_column_values(label)).to eq(expected.split(",").map(&:strip))
end
