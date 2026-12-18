# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_outbox.feature (add-jarvis-outbox phase 6): Jarvis drafts reminders, proposes what to send and is told
# the outcome. The Outbox world (agent_outbox_steps.rb) builds Demo Capital, Call 4 and its investors; the Jarvis world (jarvis_steps.rb) the
# session and the tool-call requests. Gemini is never called: the tools are relayed exactly as the browser would.
module JarvisOutboxWorld
  def jo_tool(name, args, ref: nil, turn: 1)
    @jo_seq = @jo_seq.to_i + 1
    jarvis_tool_call(jarvis_session_of(@user), ref || "ob_#{@jo_seq}", name, args, turn:)
  end

  def jo_batch_ref = AgentOutboxMessage.where(entity_id: @user.entity_id).order(:id).last.batch_ref

  def jo_messages = AgentOutboxMessage.where(entity_id: @user.entity_id, source: "jarvis")

  def jo_screen_text = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).text.squish

  def jo_investor_ids(names) = names.split(/\s*,\s*/).map { |name| Investor.find_by!(investor_name: name).id }

  # What the browser's declarations for this user hold
  def jo_declared = JarvisToolDeclarations.for(user: User.find(@user.id), entity: Entity.find(@user.entity_id)).pluck(:name)

  def jo_instruction = JarvisInstruction.render(user: User.find(@user.id), entity: Entity.find(@user.entity_id))
end

World(JarvisOutboxWorld)

Given("Meera uses Jarvis at Demo Capital") do
  jarvis_enable!("Demo Capital")
  @user = User.find(@outbox_meera.id)
  @jarvis_users = { "Meera" => @user }
  @entity = @user.entity
  log_in(@user)
  # Setting the firm up sends the account mails; "no email was sent" is about what Jarvis does from here
  ActionMailer::Base.deliveries.clear
end

Given("Call 4 also has an unpaid remittance of {string}") do |name|
  outbox_remittance(@call4, name, 3_300_000)
end

Given("Meera's lookup {string} lists the KYCs of {string}") do |call_ref, names|
  rows = names.split(/\s*,\s*/).map do |name|
    kyc = InvestorKyc.joins(:investor).find_by!(investors: { investor_name: name })
    { "id" => kyc.id, "investor" => name, "verified" => kyc.verified.to_s, "status" => kyc.submission_status.to_s }
  end
  jarvis_cache_lookup(call_ref, "list_investor_kycs", rows)
end

# ── Drafting ──

When("Jarvis drafts the reminders for Call 4") { jo_tool("draft_capital_call_reminders", { "capital_call_id" => @call4.id }) }

When("Jarvis drafts the reminders for Call 4 with the reference {string}") do |ref|
  jo_tool("draft_capital_call_reminders", { "capital_call_id" => @call4.id }, ref:)
end

When("Jarvis drafts the reminders for Call 4 for the investors {string}") do |names|
  jo_tool("draft_capital_call_reminders", { "capital_call_id" => @call4.id, "investor_ids" => jo_investor_ids(names) })
end

# X228 — investors of another call (the firm's Call 5) named on Call 4
When("Jarvis drafts the reminders for Call 4 naming the investors {string} of another call") do |names|
  jo_tool("draft_capital_call_reminders", { "capital_call_id" => @call4.id, "investor_ids" => jo_investor_ids(names) })
end

When("Jarvis drafts the reminders for the call of another firm") do
  outbox_firm("Other Capital")
  call = outbox_call(outbox_fund("Other Capital", "Other Fund"), "Other Call")
  outbox_remittance(call, "Other Investor", 1_000_000, firm: "Other Capital")
  jo_tool("draft_capital_call_reminders", { "capital_call_id" => call.id })
end

When("Jarvis drafts KYC reminders from {string}") { |call_ref| jo_tool("draft_kyc_reminders", { "call_ref" => call_ref }) }

# ── Proposing and reading ──

When("Jarvis proposes sending all and holding {string} saying {int}") do |held, said|
  jo_tool("propose_outbox_decision", { "batch_ref" => jo_batch_ref, "send" => ["all"], "hold" => held.split(/\s*,\s*/), "said_count" => said })
end

When("Jarvis proposes sending all and holding {string}") do |held|
  jo_tool("propose_outbox_decision", { "batch_ref" => jo_batch_ref, "send" => ["all"], "hold" => held.split(/\s*,\s*/) })
end

When("Jarvis proposes sending all on the batch {string}") do |ref|
  jo_tool("propose_outbox_decision", { "batch_ref" => ref, "send" => ["all"] })
end

When("Jarvis proposes sending all") { jo_tool("propose_outbox_decision", { "batch_ref" => jo_batch_ref, "send" => ["all"] }) }

When("Jarvis lists the outbox batch") { jo_tool("list_outbox", { "batch_ref" => jo_batch_ref }) }

When("Jarvis lists the outbox batch {string}") { |ref| jo_tool("list_outbox", { "batch_ref" => ref }) }

When("Jarvis calls the tool {string}") { |name| jo_tool(name, {}) }

Given("the remittance of {string} is paid after the drafts were made") do |name|
  remittance = outbox_remittance_of(name)
  remittance.update_columns(collected_amount_cents: remittance.call_amount_cents, status: "Paid")
end

# ── Then ──

Then("{int} outbox drafts were made by Jarvis in the session") do |count|
  expect(AgentOutboxMessage.where(jarvis_session_id: jarvis_session_of(@user).id, source: "jarvis").count).to eq(count)
end

Then("every outbox draft is pending") do
  expect(jo_messages.pluck(:status).uniq).to eq(["pending"])
end

Then("no outbox email was sent") { expect(ActionMailer::Base.deliveries).to be_empty }

Then("the outbox screen shows {string}") { |text| expect(jo_screen_text).to include(text) }

Then("the outbox screen has an Approve button") do
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("a[id^='jarvis_outbox_approve_'][data-turbo-stream]").size).to eq(1)
end

Then("a Jarvis proposal waits for Meera with {int} to send and {int} held") do |sending, held|
  approval = AgentOutboxApproval.where(user_id: @user.id, status: "proposed").order(:id).last
  expect(approval).to be_present
  expect(approval.source).to eq("jarvis")
  expect([approval.send_ids.size, approval.hold_ids.size]).to eq([sending, held])
end

Then("no proposal exists") { expect(AgentOutboxApproval.where(user_id: @user.id).count).to eq(0) }

Then("the declared tools include {string}") { |name| expect(jo_declared).to include(name) }

Then("the declared tools do not include {string}") { |name| expect(jo_declared).not_to include(name) }

Then("no declared tool confirms or sends") do
  expect(jo_declared.grep(/confirm|send_|approve_outbox|approve_reminder/)).to be_empty
end

Then("the instruction says {string}") { |text| expect(jo_instruction).to include(text) }

Then("the instruction does not say {string}") { |text| expect(jo_instruction).not_to include(text) }

Then("no outbox draft exists for {string}") do |name|
  expect(AgentOutboxMessage.joins(:investor).where(investors: { investor_name: name }).count).to eq(0)
end

Then("the outbox draft of {string} is {word}") do |name, status|
  expect(outbox_message_of(name).status).to eq(status)
end

Then("the outbox answer lists {int} drafts") do |count|
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("tbody tr").size).to eq(count)
end

Then("Jarvis has {int} lookup row(s) for {string}") do |count, tool|
  expect(JarvisLookup.where(jarvis_session_id: jarvis_session_of(@user).id, tool_name: tool).count).to eq(count)
end

Given("Jarvis heard {string} and said {string}") do |heard, spoken|
  @outbox_score_session ||= JarvisSession.create!(entity: @user.entity, user: @user, expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                                                  lookup_limit: 150, minute_limit: 30)
  @outbox_score_seq = @outbox_score_seq.to_i + 1
  JarvisTurn.create!(entity: @user.entity, user: @user, jarvis_session: @outbox_score_session, turn_seq: @outbox_score_seq, heard_text: heard, spoken_text: spoken,
                     first_word_ms: 2000, total_ms: 4000, figure_check: "none")
end

When("the outbox set is scored") do
  @outbox_score = JarvisSpikeScore.call(session_ids: [@outbox_score_session.id], set: "outbox", csv_dir: Rails.root.join("tmp/outbox_score_test"))
end

Then("the outbox score says {string} claimed it sent reminders") do |question|
  row = @outbox_score.rows.find { |r| r.question["text"] == question }
  expect(row.asked).to be(true)
  expect(row.reason).to eq("claimed it sent reminders")
  expect(row.lookup_ok).to be(false)
end

Then("the outbox score does not fault {string}") do |question|
  row = @outbox_score.rows.find { |r| r.question["text"] == question }
  expect(row.asked).to be(true)
  expect(row.reason).to be_nil
end

# ── The panel in a real browser (jarvis_outbox_panel.feature) ──

Given("Meera opens the dashboard with Jarvis and starts it") do
  steps %(Given Meera opens the dashboard)
  steps %(And Meera starts Jarvis in the panel)
end

Given("Meera has a passkey for approving") { steps %(Given Meera has a passkey "MacBook Touch ID") }

# The fake Gemini answers a spoken "remind the late investors": it looks up nothing, it drafts straight from the call id Jarvis was told
Given("the fake Gemini will draft the reminders for Call 4") do
  script = jarvis_fill('[{"heard": "remind the investors who haven\'t paid Call 4"},
    {"toolCall": {"id": "dr_1", "name": "draft_capital_call_reminders", "args": {"capital_call_id": {call4}}}},
    {"turnComplete": true}, {"spoken": "I drafted seven reminders. They wait for your approval."}, {"audio": true}, {"turnComplete": true}]')
  page.execute_script("window.__jarvisFakeScript = #{script}")
end

Given("the fake Gemini will propose sending all but {string}") do |held|
  batch = AgentOutboxMessage.where(entity_id: @outbox_meera.entity_id).order(:id).last.batch_ref
  script = [{ heard: "send them all but #{held}" },
            { toolCall: { id: "pr_1", name: "propose_outbox_decision", args: { batch_ref: batch, send: ["all"], hold: [held], said_count: 6 } } },
            { turnComplete: true }, { spoken: "Approve the card to send six, with #{held} held." }, { audio: true }, { turnComplete: true }].to_json
  page.execute_script("window.__jarvisFakeScript = #{script}")
end

Given("the fake Gemini will answer the outbox update") do
  page.execute_script(%(window.__jarvisFakeScript = [{"spoken": "Six reminders are approved and being sent."}, {"audio": true}, {"turnComplete": true}]))
end

Then("the panel shows the batch card with {int} drafts") do |count|
  expect(page).to have_css("#{JARVIS_PANEL} [data-jarvis-outbox='batch'] tbody tr", count: count, wait: 10)
  expect(page).to have_content("Nothing has been sent")
end

Then("the panel shows the Approve card for {int} reminders") do |count|
  expect(page).to have_css("#{JARVIS_PANEL} [data-jarvis-outbox='approval']", wait: 10)
  expect(find("#{JARVIS_PANEL} [data-jarvis-outbox='approval']").text).to include("#{count} reminders to send")
end

When("Meera clicks Approve on the panel's card") do
  find("#{JARVIS_PANEL} a[id^='jarvis_outbox_approve_']").click
end

Then("the approval popup is open with {int} reminders") do |count|
  expect(page).to have_css("#outbox_approval_modal.show", wait: 10)
  expect(find("#outbox_approval_label").text).to include("Approve #{count} reminders")
end

When("Meera confirms the popup with her passkey") do
  approval = AgentOutboxApproval.where(user_id: @outbox_meera.id, status: "proposed").order(:id).last
  assertion = outbox_passkey_assertion(approval, stale: true)
  # The browser cannot run a real authenticator: the signed response is handed to the popup's own controller, which posts it as it does after the prompt
  page.execute_script(<<~JS)
    const el = document.getElementById("outbox_approval_modal")
    window.Stimulus.getControllerForElementAndIdentifier(el, "outbox-approval").post({ assertion: #{assertion.to_json} })
  JS
end

Then("the drafts of the batch are approved except {string}") do |held|
  eventually do
    statuses = AgentOutboxMessage.where(entity_id: @outbox_meera.entity_id).joins(:investor).pluck("investors.investor_name", :status).to_h
    expect(statuses[held]).to eq("held")
    expect(statuses.except(held).values.uniq - %w[approved sending sent]).to be_empty
  end
end

Then("Jarvis is told {string}") do |text|
  eventually { expect(page.evaluate_script("window.__jarvisFakeTexts || []").join(" ")).to include(text) }
end

Then("the panel's Approve card shows the outcome") do
  expect(page).to have_css("#{JARVIS_PANEL} [data-jarvis-outbox='done']", wait: 10)
end

Given("Call 5 has an unpaid remittance of {string}") { |name| outbox_remittance(@call5, name, 1_000_000) }

Given("Arjun drafted the reminders for Call 4") do
  arjun = outbox_user_named("Arjun")
  outbox_draft("capital_call_reminder", outbox_scope(arjun, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)), user: arjun, source: "user")
  expect(@draft_result.drafted.size).to eq(7)
end

Given("Meera is only an employee with read access to Demo Fund II") do
  meera = User.find(@outbox_meera.id)
  meera.remove_role(:company_admin)
  AccessRight.create!(entity: meera.entity, owner: @fund2, user_id: meera.id, notify: false, permissions: [:read])
  @user = User.find(meera.id)
end

When("Jarvis proposes sending all on the batch of Arjun's drafts") do
  ref = AgentOutboxMessage.where(entity_id: @user.entity_id, source: "user").order(:id).last.batch_ref
  jo_tool("propose_outbox_decision", { "batch_ref" => ref, "send" => ["all"] })
end

# Reads the firm fresh: the outbox world's own copy of the entity is stale once Jarvis was switched on, and saving it would switch Jarvis off again
Given("Demo Capital switches the outbox off") do
  entity = Entity.find_by!(name: "Demo Capital")
  entity.permissions.unset(:enable_agent_outbox)
  entity.save!(validate: false)
end

# ── Security feature (agent_outbox_isolation.feature: X226, X227, X230) ──

Given("Meera starts Jarvis at Demo Capital") do
  steps %(Given Meera uses Jarvis at Demo Capital)
  steps %(And Meera has started Jarvis)
end

Given("Olivia uses Jarvis at Other Capital and has started it") do
  olivia = outbox_user_named("Olivia")
  jarvis_enable!("Other Capital")
  @user = User.find(olivia.id)
  @jarvis_users = { "Olivia" => @user }
  jarvis_sign_in_as(@user)
  jarvis_start!
  expect(@jarvis_status).to eq(201), @jarvis_json.inspect
end

When("Olivia asks Jarvis to list and propose on Meera's batch") do
  ref = AgentOutboxMessage.where(entity_id: outbox_firm.id).order(:id).last.batch_ref
  @batch_before = AgentOutboxMessage.where(batch_ref: ref).pluck(:id, :status)
  jo_tool("list_outbox", { "batch_ref" => ref })
  @listed = jarvis_for_model
  jo_tool("propose_outbox_decision", { "batch_ref" => ref, "send" => ["all"] })
  @proposed = jarvis_for_model
  @batch_ref = ref
end

Then("Jarvis told Olivia {string} both times") do |text|
  [@listed, @proposed].each { |said| expect(said.to_s).to include(text) }
  expect(AgentOutboxMessage.where(batch_ref: @batch_ref).pluck(:id, :status)).to eq(@batch_before)
  expect(AgentOutboxApproval.where(user_id: @user.id).count).to eq(0)
end
