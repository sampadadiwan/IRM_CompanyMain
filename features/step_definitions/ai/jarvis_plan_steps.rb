# frozen_string_literal: true

# Steps for jarvis_plans.feature, jarvis_plan_runs.feature and jarvis_plan_refusals.feature. The outbox world builds Demo Capital, Meera and Arjun; the Jarvis world the
# session; Gemini is never called.

# Stand-ins for steps no task or note action can be: one that waits, one that fails, one that needs a passkey
class JarvisSlowTask < JarvisCreateTask
  KEY = "slow_task"
  class << self
    attr_accessor :waiting
  end

  # After the save, before the next step (SQLite would lock the whole test database during the save)
  def difference(_record, _shown = {})
    deadline = 20.seconds.from_now
    # KEEP: bounded wait on the scenario's own signal
    sleep 0.05 while self.class.waiting && Time.current < deadline
    nil
  end
end

class JarvisFailingTask < JarvisCreateTask
  KEY = "failing_task"
  def apply = raise(JarvisAction::Failed, "The file could not be saved.")
end

# The server goes down once, just after the step was saved
class JarvisInterruptedTask < JarvisCreateTask
  KEY = "interrupted_task"
  class << self
    attr_accessor :interrupted
  end

  def difference(_record, _shown = {})
    return if self.class.interrupted

    self.class.interrupted = true
    raise Interrupt
  end
end

# Its work goes on after the save, until the scenario says it has finished
class JarvisBackgroundTask < JarvisCreateTask
  KEY = "background_task"
  class << self
    attr_accessor :finished

    def creates = "Task"
  end

  def draft_record = task
  def waiting_for(_record, _shown = {}) = self.class.finished ? nil : "1 of 2 notices made."
end

# The server goes down before the result is checked, and the result is not what the card said
class JarvisDifferentTask < JarvisInterruptedTask
  KEY = "different_task"
  def difference(record, shown = {}) = super || "2 investors, not 3."
end

# About a task an earlier step makes
class JarvisFollowUp < JarvisAction
  KEY = "follow_up"
  LABEL = "Follow up"
  ABOUT = "stand-in."
  FIELDS = [JarvisAction::Field.new(name: "task_id", type: "id", label: "Task", about: "stand-in", required: true)].freeze

  def problem = ("That task was not found." unless found)
  def preview = { "icon" => "note", "tone" => "blue", "title" => "Follow up", "desc" => "Follow up on #{found.display_details}", "sources" => [] }
  def apply = save!(Note.new(entity_id: user.entity_id, user:, owner: user, details: "About #{found.display_details}", on: Time.zone.today))

  private

  def found = find_record("task_id", Task)
end

class JarvisRiskyTask < JarvisCreateTask
  KEY = "risky_task"
  def self.risk = "emails investors"
  def self.emails_investors? = true
end

module JarvisPlanWorld
  STAND_INS = { "slow_task" => "JarvisSlowTask", "failing_task" => "JarvisFailingTask", "risky_task" => "JarvisRiskyTask",
                "interrupted_task" => "JarvisInterruptedTask", "different_task" => "JarvisDifferentTask",
                "background_task" => "JarvisBackgroundTask", "follow_up" => "JarvisFollowUp" }.freeze

  def jp_plan = JarvisPlan.where(user_id: @outbox_meera.id).order(:id).last

  def jp_tasks(text) = Task.where(entity_id: @outbox_meera.entity_id).select { |task| task.display_details.squish == text }

  def jp_task(text) = jp_tasks(text).first || raise(ActiveRecord::RecordNotFound, text)

  def jp_card = "[data-jarvis-plan]"

  # The page can show the saved task before the pretend crash has happened in the server's own thread
  def jp_wait_for_crash
    deadline = 10.seconds.from_now
    # KEEP: bounded wait on the scenario's own signal
    sleep 0.05 while @jp_down == false && Time.current < deadline
    raise "The server never went down" if @jp_down == false
  end
end
World(JarvisPlanWorld)

# What the panel posts (start, tool calls), for scenarios in a real browser: its driver can't post JSON, so Meera's own signed-in request does.
# Every other step of those scenarios is on the real screen.
module JarvisPlanPosts
  def jarvis_request(verb, path, params = {})
    return super unless page.driver.is_a?(Capybara::Playwright::Driver)

    jp_send(verb, path, params:, headers: { "Accept" => "application/json" })
  end

  def jarvis_json_post(path, body)
    return super unless page.driver.is_a?(Capybara::Playwright::Driver)

    jp_send(:post, path, params: body.to_json, headers: { "Accept" => "application/json", "CONTENT_TYPE" => "application/json" })
  end

  private

  def jp_send(verb, path, **)
    @jp_meera ||= integration_sign_in(ActionDispatch::Integration::Session.new(Rails.application), User.find(@outbox_meera.id))
    @jp_meera.public_send(verb, path, **)
    @jarvis_status = @jp_meera.response.status
    @jarvis_json = JSON.parse(@jp_meera.response.body)
  end
end

Before("@jarvis_plans") do
  # Here and not in World: this must come before JarvisSteps, whose file loads after this one
  extend(JarvisPlanPosts)

  stub_const("JarvisActionCatalogue::ACTIONS", JarvisActionCatalogue::ACTIONS.merge(JarvisPlanWorld::STAND_INS))
  JarvisInterruptedTask.interrupted = false
  JarvisDifferentTask.interrupted = false
  JarvisBackgroundTask.finished = false
end

After("@jarvis_plans") { JarvisSlowTask.waiting = false }

Given("Meera has a task {string} due {string}") do |text, date|
  Task.create!(entity: @outbox_meera.entity, for_entity: @outbox_meera.entity, user: @outbox_meera, owner: @outbox_meera, details: text, due_date: date)
end

Given("another firm has a task {string}") do |text|
  other = outbox_user("Other Person", firm: "Other Capital")
  Task.create!(entity: other.entity, for_entity: other.entity, user: other, owner: other, details: text)
end

Given("the stand-in step waits after it is saved") do
  JarvisSlowTask.waiting = true
  # On its own thread, as in production, so the page can be used while the plan runs
  allow(JarvisPlanRunJob).to receive(:perform_later) do |id|
    @jp_thread = Thread.new { Rails.application.executor.wrap { ActiveRecord::Base.connection_pool.with_connection { JarvisPlanRunJob.perform_now(id) } } }
  end
end

Given("the server goes down while the plan runs") do
  @jp_down = false
  allow(JarvisPlanRunJob).to receive(:perform_later) do |id|
    JarvisPlanRunJob.perform_now(id)
  rescue Interrupt
    @jp_down = true
  end
end

# "Look again in a few seconds" does nothing by itself here: the scenario runs the job when it wants it to look
Given("the background work takes a while") { allow(JarvisPlanRunJob).to receive(:set).and_return(double(perform_later: nil)) }

When("the background work finishes") { JarvisBackgroundTask.finished = true }

When("the background work has not moved for {int} minutes") { |minutes| jp_plan.steps.find_by!(status: "waiting").update_columns(updated_at: minutes.minutes.ago) }

Then("the plan says {string}") { |text| expect(JarvisPlanWords.for_model(jp_plan.reload)).to include(text) }

When("nothing has been heard from the plan for {int} minutes") do |minutes|
  jp_wait_for_crash
  jp_plan.update_columns(updated_at: minutes.minutes.ago)
end

When("step {int} of the plan is altered") { |step| jp_plan.steps.find_by!(position: step).update_columns(inputs: { "details" => "Pay someone else" }) }

When("the task {string} is gone") { |text| jp_task(text).destroy! }

When("Jarvis is asked to give CapHive support a task") do
  support = FactoryBot.create(:user, entity: outbox_user("Sam Support", firm: "Other Capital").entity)
  support.add_role(:support)
  jo_tool("suggest_plan", { "steps" => [{ "action" => "create_task", "values" => { "details" => "Look at this", "assigned_to" => support.id.to_s } }] })
end

When("the stand-in step goes on") do
  JarvisSlowTask.waiting = false
  @jp_thread.join(20)
end

When("Meera asks Jarvis for a plan:") do |table|
  steps = table.hashes.map do |row|
    values = row.except("action", "task").compact_blank
    values["task_id"] = jp_task(row["task"]).id.to_s if row["task"].present?
    { "action" => row["action"], "values" => values }
  end
  jo_tool("suggest_plan", { "steps" => steps })
end

When("Meera asks Jarvis to change step {int} to due {string}") do |step, date|
  jo_tool("revise_plan", { "changes" => [{ "step" => step, "values" => { "due_date" => date } }] })
end

When("Jarvis is asked to clear the text of the task {string}") do |text|
  jo_tool("suggest_plan", { "steps" => [{ "action" => "update_task", "values" => { "task_id" => jp_task(text).id.to_s, "details" => "" } }] })
end

When("Jarvis is asked to complete the task {string}") do |text|
  id = Task.all.find { |task| task.display_details.squish == text }.id
  jo_tool("suggest_plan", { "steps" => [{ "action" => "complete_task", "values" => { "task_id" => id.to_s } }] })
end

Then("Jarvis hears {string}") { |text| expect(@jarvis_json["for_model"].to_s).to include(text) }

Then("no plan exists") { expect(JarvisPlan.where(user_id: @outbox_meera.id).count).to eq(0) }

Then("CapHive support signed in as Meera has no plan tools") do
  meera = User.find(@outbox_meera.id)
  meera.support_user_id = outbox_user_named("Arjun").id
  expect(JarvisPlanPolicy.new(meera, JarvisPlan).create?).to be(false)
end

# ── On screen ──

When("Meera opens her plan") { visit jarvis_plan_path(jp_plan) }

When("Meera opens the page {string}") { |path| visit path }

When("Meera opens her plan in a second tab") do
  @jp_second_tab = open_new_window
  within_window(@jp_second_tab) do
    visit jarvis_plan_path(jp_plan)
    expect(page).to have_css(jp_card)
  end
end

When("Meera goes to the second tab") { switch_to_window(@jp_second_tab) }

When("Meera presses {string} on the plan") { |label| find(jp_card, wait: 15).click_on(label) }

When("Meera changes step {int} to {string}") do |step, text|
  # Still open after a refused change
  find("a[aria-label='Change step #{step}']").click if page.has_no_css?("#jarvis_plan_modal.show", wait: 1)
  within("#jarvis_plan_modal.show") do
    fill_in "jarvis_step_details", with: text
    click_button "Change step"
  end
end

When("Meera removes step {int} from the plan") do |step|
  expect(page).to have_no_css("#jarvis_plan_modal")
  find("button[aria-label='Remove step #{step}']").click
end

When("Meera confirms Stop in the popup") do
  within("#jarvis_plan_modal.show") { click_button "Stop after this step" }
  expect(page).to have_content("Stopping after this step.")
end

Then("the plan popup shows {string}") { |text| expect(page).to have_css("#jarvis_plan_modal.show", text:) }

Then("the plan card shows {string}") { |text| expect(page).to have_css(jp_card, text:) }

Then("the plans list shows {string}") { |text| expect(page).to have_css("#jarvis_plans tbody", text:) }

When("the task {string} becomes due {string}") { |text, date| jp_task(text).update_columns(due_date: date) }

When("the plan's stored step is altered") { jp_plan.steps.first.update_columns(inputs: { "details" => "Pay someone else" }) }

When("the plan's job runs again") do
  jp_wait_for_crash
  JarvisPlanRunJob.perform_now(jp_plan.id)
end

# X8 — what a script on the page could send: the everyday approval, for a plan that isn't one
When("a plain click is sent for the plan") do
  page.execute_script(<<~JS)
    fetch("#{approve_jarvis_plan_path(jp_plan)}", { method: "POST", credentials: "same-origin", body: new URLSearchParams({ version: #{jp_plan.version} }),
      headers: { Accept: "text/vnd.turbo-stream.html", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" } })
      .then((response) => response.text()).then((html) => window.Turbo.renderStreamMessage(html))
  JS
end

When("Meera signs the plan popup with her passkey") do
  expect(page).to have_css("#jarvis_plan_modal.show")
  # The browser can't run an authenticator: the server's question is asked for, signed by the FakeClient, and handed to the popup's controller
  plan = jp_plan
  plan.start_challenge!
  allowed = User.find(@outbox_meera.id).webauthn_credentials.pluck(:external_id)
  assertion = passkey_client(@outbox_meera).get(challenge: WebAuthn.configuration.encoder.encode(plan.challenge_bytes), allow_credentials: allowed, user_verified: true).to_json
  page.execute_script(<<~JS)
    const el = document.getElementById("jarvis_plan_modal")
    window.Stimulus.getControllerForElementAndIdentifier(el, "jarvis-plan-popup").post({ assertion: #{assertion.to_json} })
  JS
end

When("Arjun opens Meera's plan") do
  @jp_arjun = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(@jp_arjun, outbox_user_named("Arjun"))
  @jp_arjun.get jarvis_plan_path(jp_plan)
end

When("Arjun tries to {word} Meera's plan") do |action|
  @jp_arjun.post "/jarvis_plans/#{jp_plan.id}/#{action}", params: { version: jp_plan.version }
end

Then("Arjun sees {string}") do |text|
  expect(@jp_arjun.response.status).to eq(404)
  expect(@jp_arjun.response.body).to include(text)
end

Given("the fake Gemini will suggest the task {string}") do |text|
  script = [{ heard: "give me a task" },
            { toolCall: { id: "pl_1", name: "suggest_plan", args: { steps: [{ action: "create_task", values: { details: text } }] } } },
            { turnComplete: true }, { spoken: "Press Approve on the card." }, { audio: true }, { turnComplete: true }].to_json
  page.execute_script("window.__jarvisFakeScript = #{script}")
end

# ── What was saved ──

Then("there is no task {string}") { |text| expect(jp_tasks(text)).to be_empty }

Then("there is a task {string}") { |text| eventually { expect(jp_tasks(text).size).to eq(1) } }

Then("there is {int} task {string}") { |count, text| eventually { expect(jp_tasks(text).size).to eq(count) } }

Then("the task {string} is due {string}") { |text, date| eventually { expect(jp_task(text).due_date.iso8601).to eq(date) } }

Then("Arjun has the task {string} due {string}") do |text, date|
  eventually { expect([jp_task(text).assigned_to_id, jp_task(text).due_date.iso8601]).to eq([outbox_user_named("Arjun").id, date]) }
end

Then("Meera has the note {string}") do |text|
  eventually { expect(Note.where(user_id: @outbox_meera.id).map { |note| note.details.to_plain_text.squish }).to include(text) }
end

Then("there is no note {string}") { |text| expect(Note.where(user_id: @outbox_meera.id).map { |note| note.details.to_plain_text.squish }).not_to include(text) }

Then("the plan stopped because {string}") { |text| eventually { expect(jp_plan.outcome.to_s).to include(text) } }
