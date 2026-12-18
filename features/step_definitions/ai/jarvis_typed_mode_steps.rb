# frozen_string_literal: true

# add-jarvis-slow-brain phase 6 — the front door and typed mode (voice off, no Gemini). Everything runs in-process (@rack_test) except the one
# @javascript scenario (the text box has the focus). The model is ScriptedLlm; no generation call is made.
module JarvisTypedModeSteps
  CODE_TOOLS = %w[search_code read_code find_definition list_code_dir].freeze

  def jtm_page_start(type, record, label)
    jarvis_start!(page: { page_type: type, page_id: record.id, page_path: "/#{type.underscore.pluralize}/#{record.id}", page_label: label })
    expect(@jarvis_status).to eq(201), @jarvis_json.inspect
  end

  def jtm_deleted_names = jarvis_for_model["data"].pluck("name")
end
World(JarvisTypedModeSteps)

# ── Setup ──

# Quiet Capital: front door Jarvis, voice switched off, an Anthropic key and no Gemini key (H321)
Given("{string} is a GP user at {string} with voice off, the front door Jarvis and only an Anthropic key") do |full_name, firm|
  jv_prepare_firm(firm, front_door: "jarvis")
  setting = jarvis_setting(firm)
  setting.update!(jarvis_voice_enabled: false, anthropic_api_key: "test-anthropic-key")
  setting.update_columns(gemini_api_key: nil)
  @user = jarvis_user(full_name, firm)
  @entity = @user.entity
  jarvis_sign_in_as(@user)
end

Given("{string} is a GP user at {string} with voice on, the front door Jarvis and a Gemini key") do |full_name, firm|
  jarvis_stub_token
  jv_prepare_firm(firm, front_door: "jarvis")
  @user = jarvis_user(full_name, firm)
  @entity = @user.entity
  jarvis_sign_in_as(@user)
end

Given("Quinn has started a typed session") do
  jarvis_start!
  expect(@jarvis_status).to eq(201), @jarvis_json.inspect
end

Given("Meera has {int} ready and {int} delivered deep runs") do |ready, delivered|
  ready.times { |i| dp_ready_run(finished_ago: (i + 1).minutes, question: "Ready #{i}") }
  delivered.times { |i| dp_ready_run(finished_ago: (i + 1).minutes, question: "Seen #{i}").update_columns(delivered_at: Time.current) }
end

Given("Quiet Capital is set back to the Support Assistant front door") do
  jarvis_setting("Quiet Capital").update!(jarvis_voice_enabled: true, jarvis_front_door: "support_assistant")
end

Given("Meera has a finished deep run") do
  @jtm_run = dp_ready_run(finished_ago: 5.minutes)
end

Given("{string} also works at {string}") do |full_name, firm|
  @jtm_other = jarvis_user(full_name, firm)
end

Given("{string} is a GP user at {string} with Jarvis switched on") do |full_name, firm|
  jarvis_enable!(firm)
  @jtm_other = jarvis_user(full_name, firm)
end

Given("Demo Capital has a deleted document {string} filed on the fund {string}") do |name, fund_name|
  fund = jarvis_fund(fund_name)
  folder = dd_folder(@entity, "#{fund_name} Data Room")
  dd_delete(dd_document(@entity, name, folder, fund), dd_staff("Priya"))
end

# ── Actions ──

When("Quinn types {string}") { |text| jv_route(text) }

When("Quinn types a question of {int} characters") { |count| jv_route("a" * count) }

When("{word} opens the dashboard page") do |_who|
  page.driver.header("Accept", "text/html") if page.driver.respond_to?(:header)
  visit("/")
  @jtm_html = page.html
end

When("Meera starts Jarvis from the remittance page of {string}") do |_name|
  jtm_page_start("CapitalRemittance", @dd_remittance, "Anil Kulkarni remittance")
end

When("Meera starts Jarvis from the page of the capital call {string}") do |name|
  jtm_page_start("CapitalCall", @dd_call, name)
end

When("Meera asks the deleted documents tool for everything") do
  jarvis_tool_call(jarvis_session_of(@user), "dd_1", "list_deleted_documents", {}, turn: 1)
end

When("Meera asks the deleted documents tool about the fund {string}") do |name|
  jarvis_tool_call(jarvis_session_of(@user), "dd_1", "list_deleted_documents", { "fund_id" => jarvis_fund(name).id }, turn: 1)
end

When("a session instruction is rendered for Meera") do
  @jtm_instruction = JarvisInstruction.render(user: User.find(@user.id), entity: Entity.find(@user.entity_id))
end

# X326, X327 — somebody else's run: show and delivered are not found, and nothing changes
When("Omar GETs Meera's deep run") do
  jarvis_sign_in_as(@jtm_other)
  jarvis_request(:get, "/jarvis_deep_runs/#{@jtm_run.id}")
end

When("Omar PATCHes Meera's deep run as delivered") do
  jarvis_sign_in_as(@jtm_other)
  page.driver.header("Accept", "application/json")
  page.driver.browser.process(:patch, "/jarvis_deep_runs/#{@jtm_run.id}/delivered", {}.to_json, "CONTENT_TYPE" => "application/json")
  @jarvis_status = jarvis_response.status
end

# ── Outcomes ──

Then("the page has the Jarvis panel in typed mode") do
  expect(Nokogiri::HTML5(@jtm_html).at_css("#jarvis-panel[data-jarvis-typed-value='true'][data-jarvis-front-door]")).to be_present
end

Then("the page has an {string} link") { |text| expect(Nokogiri::HTML5(@jtm_html).css("#jarvis_earlier_conversations").text).to include(text) }

Then("the page offers no Support Assistant menu entry or Need help bubble") do
  expect(Nokogiri::HTML5(@jtm_html).at_css("#support-assistant-menu-item")).to be_nil
  expect(@jtm_html).to include(%(data-ai-chat-window-bubble-value="false"))
end

Then("the page still has the Support Assistant window and menu entry") do
  doc = Nokogiri::HTML5(@jtm_html)
  expect(@jtm_html).to include("support-assistant-mount")
  expect(doc.at_css("#jarvis-panel[data-jarvis-front-door]")).to be_nil
end

Then("the Jarvis panel still has the Ready answers button") do
  expect(Nokogiri::HTML5(@jtm_html).at_css("#jarvis-panel [data-jarvis-target='readyButton']")).to be_present
end

Then("the page has no talk button and no Speak toggle") do
  page.driver.header("Accept", "text/html")
  visit("/")
  @jtm_html = page.html
  doc = Nokogiri::HTML5(@jtm_html)
  expect(doc.at_css("#jarvis-panel[data-jarvis-typed-only-value='true']")).to be_present
  expect(doc.at_css("[data-jarvis-target='talk'].d-none")).to be_present
end

Then("the session started without a token") do
  expect(@jarvis_json).to include("typed_only" => true)
  expect(@jarvis_json).not_to include("token")
end

Then("the typed question started a quick run on {string}") do |model|
  run = jv_run
  expect(run.profile).to eq("quick")
  expect(run.model).to eq(model)
  expect(@jarvis_json["run_id"]).to eq(run.id)
  expect(@jarvis_json["card_html"]).to be_present
end

Then("the quick run was offered no code tools") do
  names = @scripted_llm.question_chat.tools.map(&:name)
  expect(names).not_to be_empty
  expect(names & JarvisTypedModeSteps::CODE_TOOLS).to be_empty
end

Then("the quick run stopped looking things up after {int} lookups") do |max|
  expect(@scripted_llm.question_chat.results.size).to be <= max
end

Then("the quick run is held to {int} seconds") do |seconds|
  expect(JarvisDeepRunJob::QUICK_TIMEOUT.to_i).to eq(seconds)
end

Then("the run is a full run on {string}") do |model|
  run = jv_run
  expect(run.profile).to eq("full")
  expect(run.model).to eq(model)
end

Then("the typed question was accepted") { expect(@jarvis_status).to eq(200), @jarvis_json.inspect }

Then("the launcher badge costs {int} query on deep runs per page") do |max|
  @jtm_sql = []
  panels = 0
  sql = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    @jtm_sql << payload[:sql] if payload[:sql].to_s.include?("jarvis_deep_runs") && payload[:name] != "SCHEMA"
  end
  drawn = ActiveSupport::Notifications.subscribe("render_partial.action_view") { |*, payload| panels += 1 if payload[:identifier].to_s.end_with?("jarvis/_panel.html.erb") }
  requests = 0
  served = ActiveSupport::Notifications.subscribe("process_action.action_controller") { requests += 1 }
  page.driver.header("Accept", "text/html")
  visit("/investors")
  ActiveSupport::Notifications.unsubscribe(sql)
  ActiveSupport::Notifications.unsubscribe(drawn)
  ActiveSupport::Notifications.unsubscribe(served)
  # One count per request served (the badge is the only deep-run query on the page)
  expect(panels).to be >= 1
  expect(@jtm_sql.size).to eq(max * requests), "requests=#{requests} panels=#{panels} queries=#{@jtm_sql.size}"
  expect(page).to have_css("#jarvis-panel .jv-launch .jv-ready-count[data-count='3']", visible: :all)
end

Then("no WhatsApp code path starts a deep run") do
  files = Rails.root.glob("app/**/*whatsapp*.rb")
  expect(files).not_to be_empty
  expect(files.select { |file| File.read(file).include?("JarvisDeepRun") }).to be_empty
end

Then("the deleted answer for the model names {string}") { |names| names.split(", ").each { |n| expect(jtm_deleted_names).to include(n) } }

Then("the deleted answer for the model does not name {string}") { |name| expect(jtm_deleted_names).not_to include(name) }

Then("the rendered instruction says {string}") { |text| expect(@jtm_instruction).to include(text) }

Then("the instruction does not mention ready answers") { expect(@jtm_instruction).not_to match(/answers? (is|are) ready/i) }

Then("the text box has the focus") do
  eventually { expect(page.evaluate_script("document.activeElement && document.activeElement.dataset.jarvisTarget")).to eq("question") }
end

Then("Meera's deep run is still unopened") { expect(@jtm_run.reload.delivered_at).to be_nil }

When("Quinn starts Jarvis in the panel") do
  within(JARVIS_PANEL) { click_button("Start Jarvis") }
  expect(page).to have_css("#{JARVIS_PANEL}[data-jarvis-state='listening']", wait: 10)
end

# E378 — the transcript of the conversation the deep run was saved in is the Support Assistant's existing PDF
Then("the earlier conversation downloads as the existing PDF transcript") do
  answer = AgentChatMessage.find(jv_run.reload.agent_chat_message_id)
  page.driver.header("Accept", "application/pdf")
  page.driver.browser.process(:get, "/support_agents/#{jv_agent.id}/chats/#{answer.agent_chat_session_id}/transcript")
  response = page.driver.response
  expect(response.status).to eq(200)
  expect(response.headers["Content-Type"]).to include("pdf")
end
