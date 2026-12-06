# frozen_string_literal: true

# Steps for features/ai/support_assistant/*.feature (openspec/changes/add-support-assistant).
#
# Meera Iyer is a GP user at Golden Angels; the Support Assistant is the firm's Customer Support agent.
# Questions go through the real window (ask_in_window posts the composer's own fields, as the browser
# does); jobs run inline in tests, so the controller's re-render shows the finished answer. The model
# is ScriptedLlm (features/support/scripted_llm.rb): it runs the scenario's lookups through the real
# tools, then gives the scenario's answer.

module SupportAssistantSteps
  FIXTURE_CODE = Rails.root.join("test/fixtures/support_assistant_code")

  def sa_agent = @sa_agent

  # Builds a code copy from the fixture tree as `rev` and makes it current.
  def sa_build_copy(rev = "test0001", source: FIXTURE_CODE)
    SupportAssistantCodeCopy.build!(rev, source:)
  end

  # The window's last re-render (the frame replace) as HTML
  def sa_window_html
    stream_template("replace", window_frame_id(sa_agent))
  end

  def sa_last_answer
    AgentChatMessage.where(role: "assistant").order(:id).last
  end

  def sa_switch_off(switch, entity = @entity)
    setting = entity.entity_setting
    case switch
    when "Support Assistant" then entity.permissions.unset(:enable_support_assistant)
    when "AI client integration" then entity.permissions.unset(:enable_mcp)
    when "the firm's AI client switch" then setting.update!(mcp_enabled: false)
    else raise "unknown switch #{switch}"
    end
    entity.save!(validate: false)
  end
end
World(SupportAssistantSteps)

# Each scenario gets its own code-copy folder: parallel workers never share one.
Around("@support_assistant") do |_scenario, block|
  dir = Rails.root.join("tmp/support_assistant_code_test#{ENV.fetch('TEST_ENV_NUMBER', '')}/#{SecureRandom.hex(4)}")
  previous = ENV.fetch("SUPPORT_ASSISTANT_CODE_DIR", nil)
  ENV["SUPPORT_ASSISTANT_CODE_DIR"] = dir.to_s
  block.call
ensure
  ENV["SUPPORT_ASSISTANT_CODE_DIR"] = previous
  FileUtils.rm_rf(dir) if dir
end

# ---- Setup ---------------------------------------------------------------------------------------------

Given("{string} is a GP user at {string} with the fund {string} and the Support Assistant on") do |full_name, entity_name, fund_name|
  first_name, last_name = full_name.split(" ", 2)
  @entity = FactoryBot.create(:entity, name: entity_name, entity_type: "Investment Fund")
  @user = FactoryBot.create(:user, entity: @entity, first_name:, last_name:)
  @user.add_role(:company_admin)
  @user.add_role(:employee)
  @fund = FactoryBot.create(:fund, entity: @entity, name: fund_name)
  @sa_agent = FactoryBot.create(:support_agent, entity: @entity, agent_type: "CustomerSupportAgent", name: "Customer Support",
                                                enabled: true, json_fields: { "chat_config" => { "enabled" => true } })
  @agent = @sa_agent
  enable_support_assistant!(@entity)
  sa_build_copy
  log_in(@user)
end

Given("CapHive turns off {string} for Golden Angels") do |switch|
  sa_switch_off(switch)
end

Given("Meera's role is not on the firm's allowed list") do
  @entity.entity_setting.update!(mcp_allowed_roles_list: ["approver"])
end

Given("Meera is signed in as CapHive support") do
  # user.support? — a CapHive support user working in the client's firm
  @user.add_role(:support)
end

Given("there is no code copy on this server") do
  FileUtils.rm_rf(SupportAssistantCodeCopy.base_dir)
end

Given("Meera has asked {int} questions today") do |count|
  session = AgentChatSession.create!(support_agent: sa_agent, chattable: @user, analyst: @user, channel: "web", status: "active")
  count.times { |n| session.agent_chat_messages.create!(role: "user", content: "Question #{n + 1}", channel: "web") }
end

# ---- The model's script --------------------------------------------------------------------------------

Given("the model will look up {string}") do |tool|
  @scripted_llm.calls << [tool, {}]
end

Given("the model will look up {string} with:") do |tool, json|
  @scripted_llm.calls << [tool, JSON.parse(json)]
end

Given("the model will answer:") do |text|
  @scripted_llm.answer = text
end

Given("the model will answer {string}") do |text|
  @scripted_llm.answer = text
end

Given("the AI service fails") do
  @scripted_llm.error = RubyLLM::ServerError.new("upstream down")
end

# ---- Screens ---------------------------------------------------------------------------------------------

When("Meera opens her dashboard") do
  visit "/entities/dashboard"
end

Then("the dashboard offers the Support Assistant") do
  expect(page).to have_css(".aic-window-toggle", text: "Ask Customer Support")
end

Then("the dashboard does not offer the Support Assistant") do
  expect(page).to have_no_css(".aic-window-toggle", text: "Ask Customer Support")
end

When("Meera opens the Support Assistant") do
  visit window_path(@user, agent: sa_agent)
end

Then("the Support Assistant window is refused") do
  expect(page).to have_no_css("##{window_frame_id(sa_agent)}-composer")
end

Then("the Support Assistant suggests {string}") do |question|
  expect(page).to have_css("##{window_frame_id(sa_agent)}-suggestions", text: question)
end

When("Meera asks the Support Assistant {string}") do |question|
  visit window_path(@user, agent: sa_agent) unless page.has_css?("##{window_frame_id(sa_agent)}-composer", wait: 0)
  ask_in_window(question, agent: sa_agent)
end

When("Meera asks the Support Assistant a question of {int} characters") do |length|
  visit window_path(@user, agent: sa_agent)
  ask_in_window("a" * length, agent: sa_agent)
end

When("Meera presses Ask twice on {string}") do |question|
  visit window_path(@user, agent: sa_agent)
  ask_in_window(question, agent: sa_agent)
  # The second press posts the same box again: the same request id
  ask_in_window(question, agent: sa_agent)
end

When("Meera posts the question {string} directly") do |question|
  page.driver.browser.post(support_agent_chats_path(sa_agent), { "message" => question, "chattable_type" => "User", "chattable_id" => @user.id },
                           { "HTTP_ACCEPT" => "text/vnd.turbo-stream.html" })
  @window_status = page.driver.browser.last_response.status
end

Then("the question is refused and nothing is saved") do
  expect(@window_status).not_to eq(200)
  expect(AgentChatMessage.count).to eq(0)
end

Then("the Support Assistant answers {string}") do |text|
  expect(@window_status).to eq(200)
  answers = sa_window_html.css("[data-ai-chat-answer]").map(&:text).join("\n")
  expect(answers).to include(text)
end

Then("the Support Assistant answer does not show {string}") do |text|
  expect(sa_window_html.css("[data-ai-chat-answer]").map(&:text).join("\n")).not_to include(text)
end

# E44 — the link survives the answer check whole, as the rendered answer's href
Then("the Support Assistant answer links to {string}") do |href|
  expect(sa_window_html.css("[data-ai-chat-answer] a").pluck("href")).to include(href)
end

# X54 — nothing of the link is left anywhere in the answer's markup, hrefs included
Then("the Support Assistant answer does not link to {string}") do |text|
  expect(sa_window_html.css("[data-ai-chat-answer]").to_html).not_to include(text)
end

Then("the answer is {string} with {string}") do |badge, reason|
  html = sa_window_html
  expect(html.text).to include(badge)
  expect(html.css("[data-ai-chat-answer]").map(&:text).join("\n")).to include(reason)
end

Then("the question is refused with {string}") do |reason|
  expect(@window_status).not_to eq(200)
  expect(@stream.text).to include(reason)
end

Then("the question box holds the question again") do
  box = @stream.at_css("textarea[name='message'], input[name='message']")
  expect(box&.text.presence || box&.[]("value")).to be_present
end

Then("the answer says it is based on app version {string}") do |rev|
  line = sa_window_html.at_css("[data-role='support-assistant-version']")
  expect(line&.text).to include("Based on app version #{rev}")
  expect(line.text).to include("data as of")
end

Then("the answer has no version line") do
  expect(sa_window_html.css("[data-role='support-assistant-version']")).to be_empty
end

Then("the answer recorded the steps {string}") do |labels|
  expect(sa_last_answer.metadata["progress"]).to eq(labels.split(" › "))
end

Then("Meera has {int} question(s) in the Support Assistant") do |count|
  expect(AgentChatMessage.joins(:agent_chat_session).where(agent_chat_sessions: { support_agent_id: sa_agent.id }, role: "user").count)
    .to eq(count)
end

Then("the model was not asked") do
  expect(@scripted_llm.chats).to be_empty
end

Then("the model was offered {string}") do |names|
  offered = @scripted_llm.question_chat.tools.map(&:name)
  names.split(", ").each { |name| expect(offered).to include(name) }
end

Then("the model was not offered {string}") do |names|
  offered = @scripted_llm.question_chat.tools.map(&:name)
  names.split(", ").each { |name| expect(offered).not_to include(name) }
end

Then("the lookup {string} returned {string}") do |tool, text|
  results = @scripted_llm.last_results.select { |name, _| name == tool }.map { |_, result| result.to_s }
  expect(results.join("\n")).to include(text)
end

Then("the lookup {string} did not return {string}") do |tool, text|
  results = @scripted_llm.last_results.select { |name, _| name == tool }.map { |_, result| result.to_s }
  expect(results.join("\n")).not_to include(text)
end

# ---- Background turns ------------------------------------------------------------------------------------

Given("Meera's question {string} is waiting to be answered") do |question|
  session = AgentChatSession.create!(support_agent: sa_agent, chattable: @user, analyst: @user, channel: "web", status: "active")
  session.agent_chat_messages.create!(role: "user", content: question, channel: "web")
  @sa_placeholder = session.agent_chat_messages.create!(role: "assistant", content: "Working…", channel: "web",
                                                        metadata: { "turn_status" => "queued", "progress" => ["Investigating…"] })
end

When("the waiting answer runs") do
  SupportAssistantTurnJob.perform_now(@sa_placeholder.id)
end

When("the waiting answer runs again") do
  SupportAssistantTurnJob.perform_now(@sa_placeholder.id)
end

# X55 — the chat cannot even be built (e.g. a model the provider does not know): a crash before any answer
Given("the chat cannot be set up") do
  allow(LlmService).to receive(:ruby_llm_chat).and_raise(RuntimeError, "unknown model")
end

# X55 — the job raises again after closing the turn, so the error is still reported
When("the waiting answer runs and crashes") do
  expect { SupportAssistantTurnJob.perform_now(@sa_placeholder.id) }.to raise_error(RuntimeError, "unknown model")
end

Then("the waiting answer reads {string}") do |text|
  @sa_placeholder.reload
  expect(@sa_placeholder.content).to eq(text)
  expect(@sa_placeholder.metadata["turn_status"]).to eq("failed")
end

Given("the waiting answer started {int} minutes ago") do |minutes|
  started = minutes.minutes.ago
  @sa_placeholder.update_columns(created_at: started, metadata: @sa_placeholder.metadata.merge("turn_status" => "running", "started_at" => started.iso8601))
end

When("the Support Assistant housekeeping runs") do
  SupportAssistantReadRetentionJob.perform_now
end

# ---- Read log --------------------------------------------------------------------------------------------

Then("the read log has:") do |table|
  rows = SupportAssistantRead.order(:id).map do |read|
    { "tool" => read.tool, "outcome" => read.outcome, "reason" => read.reason.to_s, "flagged" => read.flagged? ? "yes" : "no" }
  end
  expect(rows).to eq(table.hashes)
end

Then("every read is linked to the answer") do
  expect(SupportAssistantRead.where(tool: %w[search_code read_code find_definition list_code_dir list_funds]).pluck(:agent_chat_message_id).uniq)
    .to eq([sa_last_answer.id])
end

Then("no read holds file lines or data rows") do
  SupportAssistantRead.find_each do |read|
    expect(read.argument_summary.to_s.length).to be <= 255
    expect(read.argument_summary.to_s).not_to include("committed_amount - call_amount")
  end
end

Then("CapHive super users are alerted {string}") do |text|
  notes = Noticed::Notification.joins(:event).where(noticed_events: { type: "SupportAssistantReadFlaggedNotifier" })
  expect(notes.map { |note| note.message.to_s }.join("\n")).to include(text)
end

Then("CapHive super users are not alerted") do
  expect(Noticed::Notification.joins(:event).where(noticed_events: { type: "SupportAssistantReadFlaggedNotifier" })).to be_empty
end

Given("a CapHive super user {string}") do |full_name|
  first_name, last_name = full_name.split(" ", 2)
  caphive = FactoryBot.create(:entity, name: "CapHive", entity_type: "Company")
  @super_user = FactoryBot.create(:user, entity: caphive, first_name:, last_name:)
  # User#forbid_bad_role refuses add_role(:super) on purpose; production grants it in the DB
  role = Role.find_or_create_by!(name: "super")
  ActiveRecord::Base.connection.execute(
    ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", @super_user.id, role.id])
  )
end

Given("the read log has a read from {int} days ago and one from {int} days ago") do |old, older|
  [old, older].each do |days|
    SupportAssistantRead.create!(user: @user, entity: @entity, tool: "list_funds", outcome: "ok", code_rev: "rev-a",
                                 created_at: days.days.ago)
  end
end

Then("only the read from {int} days ago is kept") do |days|
  expect(SupportAssistantRead.pluck(:created_at).map { |time| (Time.zone.today - time.to_date).to_i }).to eq([days])
end

When("{string} opens Admin › Support Assistant Reads") do |_name|
  log_in(@super_user)
  visit "/admin/support_assistant_reads"
end

When("{string} opens the flagged Support Assistant reads") do |_name|
  log_in(@super_user)
  visit "/admin/support_assistant_reads?flagged=true"
end

When("Meera opens Admin › Support Assistant Reads") do
  visit "/admin/support_assistant_reads"
end

Then("the reads list shows {string}") do |text|
  expect(page).to have_content(text)
end

Then("the reads list does not show {string}") do |text|
  expect(page).to have_no_content(text)
end

Then("the reads list is refused") do
  expect(page).to have_no_css("table", text: "list_funds")
end

# ---- Code copy ---------------------------------------------------------------------------------------

When("the code copy {string} is built") do |rev|
  @sa_build = sa_build_copy(rev)
end

When("the code copy {string} is built with a secret in {string}") do |rev, path|
  source = Rails.root.join("tmp/sa_secret_source#{ENV.fetch('TEST_ENV_NUMBER', '')}-#{SecureRandom.hex(3)}")
  FileUtils.cp_r(SupportAssistantSteps::FIXTURE_CODE, source)
  # A key-shaped value written by the test itself — never kept in the repository
  File.write(source.join(path), "OPENAI = \"sk-#{'Zq9' * 12}\"\n")
  @sa_build = sa_build_copy(rev, source:)
ensure
  FileUtils.rm_rf(source) if source
end

Then("the code copy {string} is current") do |rev|
  expect(SupportAssistantCodeCopy.current_rev).to eq(rev)
end

Then("the build says {string}") do |status|
  expect(@sa_build.status.to_s).to eq(status)
end

Then("the copy {string} holds {string}") do |rev, path|
  expect(SupportAssistantCodeCopy.root(rev).join(path)).to exist
end

Then("the copy {string} does not hold {string}") do |rev, path|
  expect(SupportAssistantCodeCopy.root(rev).join(path)).not_to exist
end

Then("the copies kept are {string}") do |revs|
  kept = SupportAssistantCodeCopy.base_dir.children.select { |dir| dir.directory? && !dir.symlink? }.map { |dir| dir.basename.to_s }
  expect(kept.sort).to eq(revs.split(", ").sort)
end

When("Arjun posts a question to Golden Angels' Support Assistant") do
  page.driver.browser.post(support_agent_chats_path(sa_agent), { "message" => "Show me Golden Angels' investors",
                                                                 "chattable_type" => "User", "chattable_id" => @other_user.id },
                           { "HTTP_ACCEPT" => "text/vnd.turbo-stream.html" })
  @window_status = page.driver.browser.last_response.status
end

When("Meera asks the Support Assistant {string} {int} times") do |question, times|
  times.times do |n|
    visit window_path(@user, agent: sa_agent)
    ask_in_window("#{question} (#{n + 1})", agent: sa_agent)
  end
end

Then("there is {int} {string} alert") do |count, reason|
  expect(SupportAssistantRead.where(reason: reason, flagged: true).count).to eq(count)
end

Then("every security-named file in the app is left out of the copy or listed as not security code") do
  # E22 — the names the copy's rule matches in the real tree, minus those its folder rules already drop
  tree = Dir.mktmpdir
  begin
    files = `git -C #{Rails.root} ls-files -- app lib config docs`.split("\n")
    named = files.select { |path| File.basename(path).match?(SupportConsoleCodeArchive::SECURITY_NAME_PATTERN) }
    expect(named).not_to be_empty
    named.each do |path|
      FileUtils.mkdir_p(File.join(tree, File.dirname(path)))
      FileUtils.touch(File.join(tree, path))
    end
    SupportConsoleCodeArchive.remove_excluded(tree, variant: :support_assistant)
    kept = Dir.glob(File.join(tree, "**/*")).select { |path| File.file?(path) }.map { |path| path.delete_prefix("#{tree}/") }
    expect(kept - SupportConsoleCodeArchive.support_assistant_not_security).to be_empty
  ensure
    FileUtils.rm_rf(tree)
  end
end

Then("the Support Console's exclusions leave policies in its copy") do
  # H14 — the Support Console variant drops only its own list (credentials, keys, deploy files)
  tree = Dir.mktmpdir
  begin
    %w[app/packs/funds/policies/fund_policy.rb config/initializers/devise.rb config/master.key].each do |path|
      FileUtils.mkdir_p(File.join(tree, File.dirname(path)))
      FileUtils.touch(File.join(tree, path))
    end
    SupportConsoleCodeArchive.remove_excluded(tree)
    expect(File).to exist(File.join(tree, "app/packs/funds/policies/fund_policy.rb"))
    expect(File).to exist(File.join(tree, "config/initializers/devise.rb"))
    expect(File).not_to exist(File.join(tree, "config/master.key"))
  ensure
    FileUtils.rm_rf(tree)
  end
end

Then("the window's question box has no request id") do
  expect(page).to have_no_css("##{window_frame_id}-composer input[name='request_id']", visible: :all)
end

Then("the window's answer has no version line") do
  expect(@window_html.css("[data-role='support-assistant-version']")).to be_empty
end

Then("nothing was written to the Support Assistant read log") do
  expect(SupportAssistantRead.count).to eq(0)
end

Given("the model will look up the notifications for the investor {string}") do |name|
  @scripted_llm.calls << ["list_notifications", { "record_type" => "Investor", "record_id" => Investor.find_by!(investor_name: name).id }]
end

Given("the model will look up the explanation of the formula {string}") do |name|
  @scripted_llm.calls << ["explain_fund_formula", { "id" => FundFormula.find_by!(name:).id }]
end

Then("a copy of this repository's committed code passes the secret scan without security code") do
  dest = Dir.mktmpdir("sa_real_copy")
  begin
    copy = File.join(dest, "copy")
    SupportConsoleCodeArchive.extract("HEAD", copy, variant: :support_assistant)
    findings = SupportAssistantSecretScan.scan(copy)
    expect(findings).to be_empty, "secret-shaped values in the copy: #{findings.map { |f| "#{f['path']}:#{f['line']} #{f['kind']}" }}"
    expect(Dir.glob(File.join(copy, "**/policies"))).to be_empty
    # Review finding 2 — no server addresses: a new ops or monitoring file must be excluded too
    private_ip = /\b(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b/
    with_ips = Dir.glob(File.join(copy, "**/*")).select { |path| File.file?(path) && File.read(path, encoding: "binary").match?(private_ip) }
    expect(with_ips.map { |path| path.delete_prefix("#{copy}/") }).to be_empty
    %w[config/application.rb config/master.key config/initializers/devise.rb lib/tasks config/initializers/observability
       app/packs/ai/mcp_server/controllers].each { |path| expect(File).not_to exist(File.join(copy, path)) }
  ensure
    FileUtils.rm_rf(dest)
  end
end

# E18 — "path:line: text": the text after the second colon is at most 200 characters (MAX_LINE)
Then("every line the lookup {string} returned has at most {int} characters of text") do |tool, max|
  lines = @scripted_llm.last_results.select { |name, _| name == tool }.flat_map { |_, result| result.to_s.lines }
  expect(lines).not_to be_empty
  lines.each { |line| expect(line.split(": ", 2).last.chomp.length).to be <= max }
end

# ---- Answer rendering and WhatsApp (E24, X34) -------------------------------------------------------------

Then("the answer shows no outside image or script") do
  answers = sa_window_html.css("[data-ai-chat-answer]")
  expect(answers.css("img[src*='evil.example'], script")).to be_empty
end

# Meera's firm has WhatsApp on and her number is known; WATI is never called, the replies are recorded.
Given("Meera uses the Support Assistant on WhatsApp") do
  @entity.permissions.set(:enable_whatsapp)
  @entity.save!(validate: false)
  # WhatsApp offers only the agents of firms with an LLM key (SupportAgent.for_user); the model stays scripted
  @entity.entity_setting.update!(openai_api_key: "sk-test")
  @user.update_columns(call_code: "91", phone: FactoryBot.dialable_phone_for("91"))
  @sa_whatsapp_sent = []
  allow(WhatsappGeneralNotification).to receive(:send_session_message) do |params, **|
    @sa_whatsapp_sent << params[:message]
    "{}"
  end
  allow(WhatsappGeneralNotification).to receive(:send_interactive_buttons).and_return(false)
  allow(WhatsappGeneralNotification).to receive(:send_interactive_list).and_return(false)
end

When("Meera sends {string} on WhatsApp") do |text|
  params = { id: SecureRandom.hex(6), eventType: "message", owner: false, waId: "91#{@user.reload.phone}",
             conversationId: "conv-meera", text: }
  WhatsappAgentJob.perform_now(params.to_json)
end

Then("Meera's WhatsApp reply says {string}") do |text|
  expect(@sa_whatsapp_sent.join("\n")).to include(text)
end

Then("Meera's WhatsApp reply does not show {string}") do |text|
  expect(@sa_whatsapp_sent).not_to be_empty
  expect(@sa_whatsapp_sent.join("\n")).not_to include(text)
end

# ---- Feedback and escalation (H6) -------------------------------------------------------------------------

Then("the conversation is escalated for {string}") do |reason|
  escalation = CustomerSupportEscalation.order(:id).last
  expect(escalation&.reason).to eq(reason)
  expect(escalation.agent_chat_session.support_agent_id).to eq(sa_agent.id)
end

# Through the window: the 👍/👎 buttons' own PATCH (patch_feedback, ai_chat_steps.rb)
When("Meera rates the Support Assistant's answer {string}") do |rating|
  visit window_path(@user, agent: sa_agent)
  patch_feedback(sa_last_answer, { rating: })
end

Then("the Support Assistant's answer is rated {string}") do |rating|
  expect(AgentChatMessageFeedback.find_by!(agent_chat_message: sa_last_answer).rating).to eq(rating)
end

# ---- Read-log failure and queued turns (E29, E43) ----------------------------------------------------------

Given("the read log cannot be written") do
  allow(SupportAssistantRead).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, "disk full")
  allow(Rails.logger).to receive(:error).and_call_original
end

Then("the read-log failure was logged") do
  expect(Rails.logger).to have_received(:error).with(/\[SupportAssistantRead\] could not record list_funds/).at_least(:once)
end

Given("the waiting answer was queued {int} minutes ago") do |minutes|
  @sa_placeholder.update_columns(created_at: minutes.minutes.ago)
end

Then("the waiting answer is still waiting") do
  expect(@sa_placeholder.reload.metadata["turn_status"]).to eq("queued")
end

# ---- Data tools (H7, H8, E14) ------------------------------------------------------------------------------

Then("the model was offered every MCP tool Meera may call") do
  offered = @scripted_llm.question_chat.tools.map(&:name)
  expected = McpToolRegistry.for(@user).map(&:tool_name)
  expect(expected).not_to be_empty
  expect(offered).to include(*expected)
end

Given("Golden Angels' investor {string} committed to {string} with folio {string}") do |name, fund_name, folio_id|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family")
  investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: name)
  FactoryBot.create(:capital_commitment, fund: Fund.find_by!(name: fund_name), entity: @entity, investor:, folio_id:)
end

Given("another firm {string} has a commitment with folio {string}") do |firm, folio_id|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: firm)
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{firm} LP")
  investor = FactoryBot.create(:investor, entity: other, investor_entity:, investor_name: "#{firm} LP")
  fund = FactoryBot.create(:fund, entity: other, name: "#{firm} Fund I")
  FactoryBot.create(:capital_commitment, fund:, entity: other, investor:, folio_id:)
end

# A tool whose accessible_by? refuses the user (no tool does today; this proves the bridge honours it)
Given("the {string} tool is not for Meera's role") do |name|
  allow(McpToolRegistry.find(name)).to receive(:accessible_by?).and_return(false)
end

# ---- Isolation (X9, X12, X13) ------------------------------------------------------------------------------

# X9 — the composer's own fields plus fields a crafted post adds
When("Meera asks the Support Assistant {string} with the extra fields:") do |question, table|
  visit window_path(@user, agent: sa_agent)
  fields = all("##{window_frame_id(sa_agent)}-composer input[type='hidden']", visible: :all).to_h { |input| [input[:name], input.value] }
  other_firm = Entity.find_by(name: "Blue Peak")
  extra = table.rows_hash.transform_values do |value|
    case value
    when "Blue Peak" then other_firm&.id.to_s
    when "Blue Peak's agent" then FactoryBot.create(:support_agent, entity: other_firm, agent_type: "CustomerSupportAgent", name: "Blue CS").id.to_s
    else value
    end
  end
  page.driver.browser.post(support_agent_chats_path(sa_agent), fields.merge(extra).merge("message" => question),
                           { "HTTP_ACCEPT" => "text/vnd.turbo-stream.html" })
  @window_status = page.driver.browser.last_response.status
  @stream = Nokogiri::HTML5.fragment(page.driver.browser.last_response.body)
end

When("Meera opens her firm's settings") do
  visit edit_entity_path(@entity)
end

Then("the settings have no Support Assistant switch") do
  expect(page).to have_css("form")
  expect(page).to have_no_field("entity[permissions][]", with: "enable_support_assistant")
  expect(page).to have_no_content("Enable Support Assistant")
end

# The switch is not on the screen, so this is the crafted post a firm admin could send
When("Meera saves her firm's settings with the Support Assistant switched on") do
  page.driver.submit :patch, entity_path(@entity), { entity: { name: @entity.name, permissions: %w[enable_mcp enable_support_assistant] } }
end

Then("the Support Assistant is still off for Golden Angels") do
  expect(@entity.reload.permissions.enable_support_assistant?).to be(false)
end

Given("the model will look up {string} for Blue Peak's commitment {string}") do |name, folio_id|
  @scripted_llm.calls << [name, { "commitment_id" => CapitalCommitment.find_by!(folio_id:).id }]
end

Then("both {string} lookups say {string}") do |tool, text|
  results = @scripted_llm.last_results.select { |name, _| name == tool }.map { |_, result| result.to_s }
  expect(results.size).to eq(2)
  results.each { |result| expect(result).to include(text) }
end
