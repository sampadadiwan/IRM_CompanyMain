# frozen_string_literal: true

# Steps for features/ai/support_assistant/*.feature (openspec/changes/add-support-assistant).
#
# Meera Iyer is a GP user at Golden Angels; the Support Assistant is the firm's Customer Support agent.
# Everything runs in the browser (Playwright), as Meera uses it: she opens the window from the dashboard's
# "Need help?" bubble, types the question and presses Ask. Jobs run inline in tests, so the window Turbo
# re-renders from the response already holds the finished answer. Requests the screen never offers (a
# second tab, a crafted or forged post) are sent with fetch from the signed-in page (sa_post_from_page).
# The model is ScriptedLlm (features/support/scripted_llm.rb): it runs the scenario's lookups through the
# real tools, then gives the scenario's answer.

module SupportAssistantSteps
  FIXTURE_CODE = Rails.root.join("test/fixtures/support_assistant_code")

  def sa_agent = @sa_agent

  # Builds a code copy from the fixture tree as `rev` and makes it current.
  def sa_build_copy(rev = "test0001", source: FIXTURE_CODE)
    SupportAssistantCodeCopy.build!(rev, source:)
  end

  def sa_frame(agent = sa_agent) = window_frame_id(agent)

  # H40 — the firm's task with this text. details is rich text (has_rich_text), not a column, so the
  # match is on its plain text
  def sa_task(details)
    Task.where(entity: @entity).find { |task| task.display_details == details } ||
      raise(ActiveRecord::RecordNotFound, "No task #{details.inspect} at #{@entity.name}")
  end

  # The window as the browser shows it now, hidden parts (folded steps) included
  def sa_window_html(agent = sa_agent)
    doc = Nokogiri::HTML5(page.html)
    # The layout's <template> holds an unused copy of the window (E51): only the one on the page counts
    doc.css("template").each(&:remove)
    doc.at_css("##{sa_frame(agent)}") || Nokogiri::HTML5.fragment("")
  end

  # Opens the agent's window from its "Need help?" bubble on the page (the dashboard for Meera's
  # Support Assistant); a window already open is used as it is.
  def sa_open_window(agent = sa_agent, path: "/entities/dashboard")
    return if page.has_css?("##{sa_frame(agent)}-question", wait: 0)

    visit path
    find(".aic-window-toggle").click
    expect(page).to have_css("##{sa_frame(agent)}-question", wait: 30)
  end

  # Types the question and presses Ask (E45: Ask must be enabled, a new conversation included), then
  # waits for the server's reply: Turbo replaces the window (answered) or the box (refused), and either
  # removes the marker set on the old box.
  def sa_ask(question, agent = sa_agent, path: "/entities/dashboard")
    sa_open_window(agent, path:)
    find("##{sa_frame(agent)}-question").set(question)
    page.execute_script("document.getElementById(arguments[0]).dataset.saAsked = '1'", "#{sa_frame(agent)}-composer")
    find("##{sa_frame(agent)}-ask:not([disabled])").click
    expect(page).to have_no_css("##{sa_frame(agent)}-composer[data-sa-asked]", wait: 60)
  end

  # The hidden fields of the window's own question box (conversation, record, request id)
  def sa_composer_fields(agent = sa_agent)
    all("##{sa_frame(agent)}-composer input[type='hidden']", visible: :all).to_h { |input| [input[:name], input.value] }
  end

  # A post the screen does not offer — another tab, a retry, a crafted or forged request. Sent with fetch
  # from the signed-in page with its CSRF token and Turbo's Accept header, as Turbo sends the box; a
  # turbo-stream reply is applied to the page as Turbo would. Redirects are not followed, so a refusal
  # never reads as 200. Sets @window_status and @sa_post_body.
  def sa_post_from_page(path, fields)
    visit "/entities/dashboard" unless page.has_css?("meta[name='csrf-token']", visible: :all, wait: 0)
    page.execute_script(<<~JS, path, fields.to_a)
      const [path, fields] = arguments;
      const body = new FormData();
      fields.forEach(([name, value]) => body.append(name, value));
      const token = document.querySelector("meta[name='csrf-token']")?.content || "";
      const root = document.documentElement;
      root.dataset.saPost = "pending";
      fetch(path, { method: "POST", body, redirect: "manual", credentials: "same-origin",
                    headers: { "Accept": "text/vnd.turbo-stream.html", "X-CSRF-Token": token } })
        .then(async (response) => {
          const text = response.type === "opaqueredirect" ? "" : await response.text();
          window.saPostBody = text;
          if ((response.headers.get("Content-Type") || "").includes("turbo-stream")) window.Turbo?.renderStreamMessage(text);
          root.dataset.saPost = String(response.status);
        })
        .catch((error) => { window.saPostBody = String(error); root.dataset.saPost = "failed"; });
    JS
    expect(page).to have_no_css("html[data-sa-post='pending']", visible: :all, wait: 60)
    @window_status = page.evaluate_script("document.documentElement.dataset.saPost").to_i
    @sa_post_body = Nokogiri::HTML5.fragment(page.evaluate_script("window.saPostBody").to_s)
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

# X64 — curr_role is what FundBasePolicy::Scope switches on (for_investor); set as a persona switch leaves it
Given("Meera is in the investor persona") do
  @user.update_columns(curr_role: "investor")
end

# X64 — the rm role sends FundBasePolicy::Scope down for_rm, whatever the persona
Given("Meera holds the RM role") do
  @user.add_role(:rm)
end

# X7 — "Login as": Meera's account with the support user's id in the session (UsersController#login_as), set on
# the next request the way Warden's login_as signs a user in
Given("Meera is signed in as CapHive support") do
  support_user = FactoryBot.create(:user, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  support_user.add_role(:support)
  Warden.on_next_request { |proxy| proxy.raw_session[:support_user_id] = support_user.id }
end

Given("CapHive turns on the Support Assistant for Golden Angels") do
  enable_support_assistant!(@entity)
end

# X7 — the client's own sign-in after support's: a new browser session, so the "Login as" mark is gone with the old one
When("Meera signs in herself and opens the Support Assistant") do
  Capybara.current_session.reset!
  log_in(@user)
  sa_open_window
end

Then("Meera's Support Assistant does not show support's question {string}") do |question|
  # The question was saved, as support's (else its absence below would prove nothing)
  asked = AgentChatMessage.where(role: "user", content: question).map(&:agent_chat_session)
  expect(asked.map { |session| [session.analyst_id, session.support_user_id.present?] }).to eq([[@user.id, true]])
  # Neither in the open thread nor in the Conversations list (hidden parts included)
  expect(sa_window_html.text).not_to include(question)
  expect(sa_window_html.css("[data-ai-chat-answer]")).to be_empty
end

# H41 — CapHive support's own login in the firm: the support role, nobody impersonated
Given("Meera's login is CapHive support's own login in the firm") do
  @user.add_role(:support)
end

Given("there is no code copy on this server") do
  FileUtils.rm_rf(SupportAssistantCodeCopy.base_dir)
end

Given("Meera has asked {int} questions today") do |count|
  session = AgentChatSession.create!(support_agent: sa_agent, chattable: @user, analyst: @user, channel: "web", status: "active")
  count.times do |n|
    session.agent_chat_messages.create!(role: "user", content: "Question #{n + 1}", channel: "web")
    # X70 — each asked question is also counted, as the window counts it when it saves one
    SupportAssistantLimits.count_question(@user, sa_agent)
  end
end

# X70 — the window offers no delete; a direct DELETE from Meera's signed-in page (her session and CSRF token), one
# per conversation, as a script would send it
When("Meera deletes all her Support Assistant conversations") do
  visit "/entities/dashboard" unless page.has_css?("meta[name='csrf-token']", visible: :all, wait: 0)
  paths = AgentChatSession.where(support_agent: sa_agent, analyst: @user).map { |session| support_agent_chat_path(sa_agent, session) }
  expect(paths).not_to be_empty
  statuses = page.evaluate_async_script(<<~JS, paths)
    const [paths, done] = arguments;
    const token = document.querySelector("meta[name='csrf-token']")?.content || "";
    Promise.all(paths.map((path) => fetch(path, { method: "DELETE", credentials: "same-origin",
                                                  headers: { "X-CSRF-Token": token } }).then((r) => r.status)))
      .then(done);
  JS
  # Capybara's `all` is the page finder here, so the statuses are compared as a list
  expect(statuses).to eq([204] * paths.size)
  # H49 — deleting only marks a conversation: none is left for Meera, every one is still kept
  expect(AgentChatSession.kept.where(support_agent: sa_agent, analyst: @user)).to be_empty
  expect(AgentChatSession.where(support_agent: sa_agent, analyst: @user).count).to eq(paths.size)
end

# ---- The model's script --------------------------------------------------------------------------------

Given("the model will look up {string}") do |tool|
  @scripted_llm.calls << [tool, {}]
end

# E5 — as many lookups as it takes to pass the limit
Given("the model will look up {string} {int} times") do |tool, times|
  times.times { @scripted_llm.calls << [tool, {}] }
end

Then("the model was asked for its last answer") do
  expect(@scripted_llm.question_chat.instance_variable_get(:@answer_now)).to be(true)
end

Then("the conversation is not escalated") do
  expect(CustomerSupportEscalation.where(entity_id: @entity.id)).to be_none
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

# H40 — the answer a model following "Linking records" gives: a table whose Task cell links to the task's
# view_link (/tasks/<id>, as list_tasks returns it)
Given("the model will answer with a table linking the task {string}") do |details|
  task = sa_task(details)
  # The due date as the app shows it, so the row reads like a real answer
  @scripted_llm.answer = <<~MD
    ## Summary
    You have 1 pending task.

    ## Details
    | Due Date | Task |
    |---|---|
    | #{I18n.l(task.due_date)} | [#{details}](/tasks/#{task.id}) |
  MD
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

# The bubble on the dashboard, as Meera opens it
When("Meera opens the Support Assistant") do
  sa_open_window
end

# X1–X7 — the window's own address typed into the browser, with the bubble hidden
When("Meera opens the Support Assistant's address directly") do
  visit window_path(@user, agent: sa_agent)
end

Then("the Support Assistant window is refused") do
  expect(page).to have_no_css("##{sa_frame}-composer")
end

Then("the Support Assistant suggests {string}") do |question|
  expect(page).to have_css("##{sa_frame}-suggestions", text: question)
end

When("Meera asks the Support Assistant {string}") do |question|
  sa_ask(question)
end

When("Meera asks the Support Assistant a question of {int} characters") do |length|
  sa_ask("a" * length)
end

# E2 — a double click on Ask; then the same box sent again (a retry: the same request id)
When("Meera presses Ask twice on {string}") do |question|
  sa_open_window
  fields = sa_composer_fields
  find("##{sa_frame}-question").set(question)
  page.execute_script("document.getElementById(arguments[0]).dataset.saAsked = '1'", "#{sa_frame}-composer")
  find("##{sa_frame}-ask:not([disabled])").double_click
  expect(page).to have_no_css("##{sa_frame}-composer[data-sa-asked]", wait: 60)
  sa_post_from_page(support_agent_chats_path(sa_agent), fields.merge("message" => question))
end

# E45 — the box as the window draws it: Ask is pressable unless an answer is still being worked on
Then("Meera can press Ask") do
  find("##{sa_frame}-question").set("Why?")
  expect(page).to have_css("##{sa_frame}-ask:not([disabled])")
end

Then("Meera cannot press Ask") do
  expect(page).to have_css("##{sa_frame}-ask[disabled]")
end

# E42 — the same conversation asked from another tab while its answer runs (this tab's Ask is disabled)
When("Meera asks {string} from another tab") do |question|
  sa_post_from_page(support_agent_chats_path(sa_agent), sa_composer_fields.merge("message" => question))
end

# X2, X5 — no window on the page: the post a forged request would send
When("Meera posts the question {string} directly") do |question|
  visit "/entities/dashboard"
  sa_post_from_page(support_agent_chats_path(sa_agent), { "message" => question, "chattable_type" => "User", "chattable_id" => @user.id })
end

Then("the question is refused and nothing is saved") do
  expect(@window_status).not_to eq(200)
  expect(AgentChatMessage.count).to eq(0)
end

Then("the Support Assistant answers {string}") do |text|
  expect(page).to have_css("##{sa_frame} [data-ai-chat-answer]", visible: :all, wait: 30)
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

# Pressed in the window: the reason shows as the answer; sent from another tab: the reply says it
Then("the question is refused with {string}") do |reason|
  shown = [sa_window_html.css("[data-ai-chat-answer]").map(&:text).join("\n"), @sa_post_body&.text].compact.join("\n")
  expect(shown).to include(reason)
  expect(@window_status).not_to eq(200) if @sa_post_body
end

Then("the question box holds the question again") do
  expect(find("##{sa_frame}-question").value).to be_present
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
  # The questions in the conversations Meera still has (H49: a deleted one is kept, but not hers to see)
  expect(AgentChatMessage.joins(:agent_chat_session).where(agent_chat_sessions: { support_agent_id: sa_agent.id, deleted_at: nil }, role: "user").count)
    .to eq(count)
end

# X69 — chats with tools are questions (the answer judge and titles have none)
Then("the model was asked {int} question(s)") do |count|
  expect(@scripted_llm.chats.count { |chat| chat.tools.any? }).to eq(count)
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

# X67 — one line of code written by the test itself into a fixture tree
When("the code copy {string} is built with {string} in {string}") do |rev, code, path|
  source = Rails.root.join("tmp/sa_code_source#{ENV.fetch('TEST_ENV_NUMBER', '')}-#{SecureRandom.hex(3)}")
  FileUtils.cp_r(SupportAssistantSteps::FIXTURE_CODE, source)
  FileUtils.mkdir_p(source.join(File.dirname(path)))
  File.write(source.join(path), "class FixtureCallback\n  def valid?(key, body)\n    #{code}\n  end\nend\n")
  @sa_build = sa_build_copy(rev, source:)
ensure
  FileUtils.rm_rf(source) if source
end

# X66 — the Support Assistant's exclusions applied to this repository's files as they are now (committed or not),
# so a path moved or renamed in this change is checked as it will ship
Then("a copy of this repository's working tree does not hold:") do |table|
  @sa_tree_copy = Dir.mktmpdir("sa_tree_copy")
  files = `git -C #{Rails.root} ls-files -co --exclude-standard -- #{SupportConsoleCodeArchive::INCLUDED.join(' ')}`.split("\n")
  files.each do |path|
    source = Rails.root.join(path)
    next unless File.file?(source)

    FileUtils.mkdir_p(File.join(@sa_tree_copy, File.dirname(path)))
    FileUtils.cp(source, File.join(@sa_tree_copy, path))
  end
  SupportConsoleCodeArchive.remove_excluded(@sa_tree_copy, variant: :support_assistant)
  # Every row is checked, then all misses reported together
  present = table.hashes.select { |row| File.exist?(File.join(@sa_tree_copy, row["path"])) }
  expect(present).to be_empty, "still in the copy: #{present.map { |row| "#{row['path']} (#{row['kind']})" }}"
end

Then("that copy holds {string}") do |path|
  expect(File).to exist(File.join(@sa_tree_copy, path))
end

Then("that copy holds {string} without {string}") do |path, text|
  expect(File.read(File.join(@sa_tree_copy, path))).not_to include(text)
end

After { FileUtils.rm_rf(@sa_tree_copy) if @sa_tree_copy }

# X65, E54 — one YAML line written by the test itself into a fixture tree, never kept in the repository
When("the code copy {string} is built with the YAML line {string} in {string}") do |rev, line, path|
  source = Rails.root.join("tmp/sa_yaml_source#{ENV.fetch('TEST_ENV_NUMBER', '')}-#{SecureRandom.hex(3)}")
  FileUtils.cp_r(SupportAssistantSteps::FIXTURE_CODE, source)
  FileUtils.mkdir_p(source.join(File.dirname(path)))
  File.write(source.join(path), "production:\n  #{line}\n")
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

# X8 — Arjun's own signed-in page sends what a forged request would: Golden Angels' agent
When("Arjun posts a question to Golden Angels' Support Assistant") do
  visit "/entities/dashboard"
  sa_post_from_page(support_agent_chats_path(sa_agent), { "message" => "Show me Golden Angels' investors",
                                                          "chattable_type" => "User", "chattable_id" => @other_user.id })
end

When("Meera asks the Support Assistant {string} {int} times") do |question, times|
  times.times do |n|
    sa_ask("#{question} (#{n + 1})")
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
  expect(sa_window_html(@agent).css("[data-role='support-assistant-version']")).to be_empty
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
  # Her own WhatsApp switch is on: only then does WhatsApp answer her number (whatsapp-assistant-trust, D1)
  @user.update_columns(call_code: "91", phone: FactoryBot.dialable_phone_for("91"), whatsapp_enabled: true)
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

# E56 — a question longer than the limit, sent as one WhatsApp message
When("Meera sends a question of {int} characters on WhatsApp") do |length|
  step %(Meera sends "#{'a' * length}" on WhatsApp)
end

Then("Meera's WhatsApp reply says {string}") do |text|
  expect(@sa_whatsapp_sent.join("\n")).to include(text)
end

Then("Meera's WhatsApp reply does not show {string}") do |text|
  expect(@sa_whatsapp_sent).not_to be_empty
  expect(@sa_whatsapp_sent.join("\n")).not_to include(text)
end

# X71 — checked in the browser: the class would have to be on an element of the rendered answer
Then("the answer has no element with the class {string}") do |klass|
  expect(page).to have_css("[data-ai-chat-answer]", wait: 10)
  expect(page).to have_no_css("[data-ai-chat-answer] .#{klass}")
end

# H40 — the task's name in the answer is a link to that task's page, kept whole by the answer check
Then("the Support Assistant answer links {string} to its task") do |details|
  task = sa_task(details)
  # Only the window on the page counts (sa_window_html drops the layout's unused <template> copy)
  hrefs = sa_window_html.css("[data-ai-chat-answer] a").select { |a| a.text.strip == details }.pluck("href")
  expect(hrefs).to eq(["/tasks/#{task.id}"])
end

# H40 — Meera clicks the link in the answer, as she would in the window
When("Meera follows the answer's link {string}") do |text|
  within("##{sa_frame}") { find("[data-ai-chat-answer] a", text:).click }
end

# H40 — the click lands on the task's own page
Then("Meera is on the task {string}") do |details|
  task = sa_task(details)
  expect(page).to have_current_path("/tasks/#{task.id}", wait: 15)
  expect(page).to have_content(details)
end

Then("the answer's link {string} opens in a new tab without its opener") do |text|
  link = find("[data-ai-chat-answer] a", text:)
  expect(link[:target]).to eq("_blank")
  expect(link[:rel].to_s.split).to include("noopener", "noreferrer", "nofollow")
end

# Chart.js sizes the canvas inline (box-sizing) once the chart-renderer controller has drawn it
Then("the answer's chart is drawn") do
  expect(page).to have_css("[data-ai-chat-answer] [data-controller='chart-renderer'] canvas[style*='box-sizing']", wait: 15)
end

# ---- Feedback and escalation (H6) -------------------------------------------------------------------------

Then("the conversation is escalated for {string}") do |reason|
  escalation = CustomerSupportEscalation.order(:id).last
  expect(escalation&.reason).to eq(reason)
  expect(escalation.agent_chat_session.support_agent_id).to eq(sa_agent.id)
end

# The 👍/👎 buttons under the answer in the window
When("Meera rates the Support Assistant's answer {string}") do |rating|
  sa_open_window
  find("##{ActionView::RecordIdentifier.dom_id(sa_last_answer)} [data-rating='#{rating}']").click
end

Then("the Support Assistant's answer is rated {string}") do |rating|
  # the buttons save in the background: wait for the row
  page.document.synchronize(10) do
    feedback = AgentChatMessageFeedback.find_by(agent_chat_message: sa_last_answer)
    raise Capybara::ExpectationNotMet, "not rated yet" unless feedback&.rating == rating
  end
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

# X9 — the window's own box fields plus fields a crafted post adds, sent from the signed-in page
When("Meera asks the Support Assistant {string} with the extra fields:") do |question, table|
  sa_open_window
  other_firm = Entity.find_by(name: "Blue Peak")
  extra = table.rows_hash.transform_values do |value|
    case value
    when "Blue Peak" then other_firm&.id.to_s
    when "Blue Peak's agent" then FactoryBot.create(:support_agent, entity: other_firm, agent_type: "CustomerSupportAgent", name: "Blue CS").id.to_s
    else value
    end
  end
  sa_post_from_page(support_agent_chats_path(sa_agent), sa_composer_fields.merge(extra).merge("message" => question))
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
  browser_submit(:patch, entity_path(@entity), { entity: { name: @entity.name, permissions: %w[enable_mcp enable_support_assistant] } })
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

# ---- Other chats, in the browser (H33, E38) ---------------------------------------------------------------

# H33 — another agent's window, on the agent's own page, opened from its bubble
When("Priya opens the Portfolio Assistant's window on its page") do
  sa_open_window(@agent, path: support_agent_path(@agent))
end

When("Priya asks the Portfolio Assistant {string}") do |question|
  sa_ask(question, @agent, path: support_agent_path(@agent))
end

Then("the Portfolio Assistant window shows the question {string} and the answer {string}") do |question, answer|
  expect(page).to have_css("##{sa_frame(@agent)} .aic-question", text: question)
  expect(sa_window_html(@agent).css("[data-ai-chat-answer]").map(&:text).join).to include(answer)
end

# E38 — the Assistants page's own box
When("Priya types {string} in the assistant and presses Ask") do |question|
  find("#assistant-question").set(question)
  find("#assistant-ask:not([disabled])").click
end

Then("the assistant page shows the question {string} with an answer under it") do |question|
  expect(page).to have_css("#assistant-chat-items .aic-question", text: question, wait: 30)
  expect(page).to have_css("#assistant-chat-items [data-ai-chat-answer]", visible: :all)
end

# ---- On every page: S, the "+" menu, this page's chip (business-rules § 12) -----------------------------

When("Meera opens the fund {string}") do |name|
  visit fund_path(Fund.find_by!(name:))
end

When("Meera opens the funds list") do
  visit funds_path
end

# A real key press on the page (nothing focused), as Meera presses it
When("Meera presses {string}") do |keys|
  keys.split(" then ").each do |key|
    page.driver.with_playwright_page { |pw| pw.keyboard.press(key) }
  end
end

When("Meera picks {string} from the breadcrumb + menu") do |label|
  find("#quick-capture-menu > button").click
  find("#quick-capture-menu .dropdown-item", text: label).click
end

Then("the breadcrumb + menu has no {string}") do |label|
  find("#quick-capture-menu > button").click
  expect(page).to have_css("#quick-capture-menu .dropdown-menu.show")
  expect(page).to have_no_css("#quick-capture-menu .dropdown-item", text: label)
end

# H37 — opens 960px wide (less on a narrow screen), 80% of the screen tall, centred, ready to type in
Then("the Support Assistant opens wide and centred, ready to type") do
  expect(page).to have_css("##{sa_frame}-question", wait: 30)
  box = page.evaluate_script(<<~JS)
    (() => { const r = document.querySelector(".aic-window-medium").getBoundingClientRect();
             return { l: r.left, t: r.top, w: r.width, h: r.height, vw: window.innerWidth, vh: window.innerHeight } })()
  JS
  expect(box["w"]).to be_within(2).of([960, box["vw"] - 48].min)
  expect(box["h"]).to be_within(2).of([box["vh"] * 0.8, box["vh"] - 48].min)
  expect(box["l"]).to be_within(2).of((box["vw"] - box["w"]) / 2)
  expect(box["t"]).to be_within(2).of((box["vh"] - box["h"]) / 2)
  expect(page.evaluate_script("document.activeElement.id")).to eq("#{sa_frame}-question")
end

# H38 — S starts afresh: the window shows an empty conversation, not the last one (also after an answer
# has redrawn the window, whose frame then has no src of its own)
Then("the Support Assistant shows a new conversation") do
  expect(page).to have_css("##{sa_frame}-thread-empty", wait: 30)
  expect(find("##{sa_frame}-composer input[name='new_session']", visible: :all).value).to eq("1")
end

Given("Meera asked the Support Assistant {string} earlier") do |question|
  session = AgentChatSession.create!(support_agent: sa_agent, chattable: @user, analyst: @user, channel: "web", status: "active")
  session.agent_chat_messages.create!(role: "user", content: question, channel: "web")
  session.agent_chat_messages.create!(role: "assistant", content: "Answered.", channel: "web", metadata: { "turn_status" => "completed" })
end

Then("Meera's earlier question {string} is still in the Support Assistant's conversations") do |question|
  expect(page).to have_css("##{sa_frame}", text: question, visible: :all)
end

# E53 — the window is still on the page (S can open it again) but no longer shown
Then("the Support Assistant is closed") do
  expect(page).to have_no_css(".aic-window-medium", visible: true)
  expect(page).to have_css("[data-support-assistant-window]", visible: :all)
end

Then("the Support Assistant does not open") do
  expect(page).to have_no_css("[data-support-assistant-window]", visible: :all)
  expect(page).to have_no_css("##{sa_frame}-question")
end

Then("the Support Assistant offers this page {string}") do |text|
  chip = find("##{sa_frame}-page-ref")
  expect(chip).to have_css(".aic-page-ref-chip", text: "This page: #{text}")
  expect(find("##{sa_frame}-include-page", visible: :all)).to be_checked
  expect(chip).to have_text("Included in your question")
end

When("Meera leaves the page out of the question") do
  find("##{sa_frame}-page-ref .aic-page-ref-chip").click
  expect(find("##{sa_frame}-include-page", visible: :all)).not_to be_checked
  expect(page).to have_css("##{sa_frame}-page-ref", text: "Left out — click to include")
end

When("Meera starts a new Support Assistant conversation") do
  find("##{sa_frame} a[href*='new_session=1']", match: :first).click
  expect(page).to have_css("##{sa_frame}-thread-empty", wait: 30)
end

Then("the model was told the question is about {string}") do |text|
  instructions = @scripted_llm.question_chat.instructions
  expect(instructions).to include("## The page the user asked from")
  expect(instructions).to include(text)
end

Then("the model was not told about any page") do
  expect(@scripted_llm.question_chat.instructions).not_to include("## The page the user asked from")
end

# E50 — real key presses into the box: every "s" stays in the question
When("Meera types {string} in the Support Assistant box") do |text|
  find("##{sa_frame}-question").send_keys(text)
end

Then("the Support Assistant box holds {string}") do |text|
  expect(find("##{sa_frame}-question").value).to eq(text)
end

Then("Meera is on the investors list") do
  expect(page).to have_current_path("/investors", ignore_query: true, wait: 30)
end

# X56, X57 — the window's own box fields with a page reference it never offered, sent from the page
When("Meera asks {string} about the page {string} from another tab") do |question, page_spec|
  fields = sa_composer_fields.reject { |name, _| name.start_with?("page_") }.merge("message" => question, "include_page" => "1")
  case page_spec
  when /\ABlue Peak's fund\z/
    fund = Fund.find_by!(name: "Blue Peak Fund I")
    fields.update("page_type" => "Fund", "page_id" => fund.id.to_s, "page_path" => "/funds/#{fund.id}", "page_label" => fund.name)
  else
    fields["page_path"] = page_spec
    fields["page_label"] = "Somewhere"
  end
  sa_post_from_page(support_agent_chats_path(sa_agent), fields)
  # X56, X57 — the page is dropped without a word: the question itself is taken and the window redrawn
  expect(@window_status).to eq(200)
  expect(@sa_post_body.css("turbo-stream").size).to be_positive
end

Then("Meera's question saved no page") do
  question = AgentChatMessage.where(role: "user").order(:id).last
  expect(question.metadata.to_h).not_to have_key("page_ref")
end

Given("Golden Angels does not have the Support Assistant") do
  sa_switch_off("Support Assistant")
end

# H39 — what the system prompt tells the model (CapHive terms)
Then("the model's instructions say {string}") do |text|
  expect(@scripted_llm.question_chat.instructions).to include(text)
end

When("Meera closes the Support Assistant") do
  find("##{sa_frame} button[data-action='ai-chat-window#close']").click
  expect(page).to have_no_css(".aic-window-medium", visible: true)
end

# X59 — the fund-firm user acting as an investor (investor persona): the LP side has no Support Assistant
Given("Meera is acting as an investor") do
  @user.add_role(:investor)
  @user.update!(curr_role: "investor")
end

# X72 — a name the user could have typed in their own profile (set directly: the profile form is not under test)
Given("Meera's last name is {string}") do |last_name|
  @user.update_columns(last_name:)
end

Then("the model's instructions do not say {string}") do |text|
  expect(@scripted_llm.question_chat.instructions).not_to include(text)
end

# X60 — a record name with a quote and an instruction in it
Given("Golden Angels also has the fund {string}") do |name|
  @fund = FactoryBot.create(:fund, entity: @entity, name:)
end

Then("the page's name reached the model quoted as {string}") do |quoted|
  expect(@scripted_llm.question_chat.instructions).to include(quoted)
end

# E51 — a Turbo visit away and back: the page comes from Turbo's cache, as Back does in a browser
When("Meera follows the breadcrumb {string}") do |crumb|
  find("ol.breadcrumb a", text: crumb, match: :first).click
  expect(page).to have_current_path(funds_path, ignore_query: true)
end

When("Meera goes back") do
  page.go_back
  expect(page).to have_current_path(fund_path(@fund))
  # E51 — the cached copy is shown, then the window is drawn again from the layout's template; wait, as a
  # person would, until the window and the keyboard shortcuts are live again (both controllers connected)
  expect(page).to have_css("[data-support-assistant-window]", visible: :all, wait: 10)
  page.document.synchronize(10) do
    live = page.evaluate_script(<<~JS)
      (() => { const win = document.querySelector("[data-support-assistant-window]");
               return !!(window.Stimulus.getControllerForElementAndIdentifier(win, "ai-chat-window") &&
                         window.Stimulus.getControllerForElementAndIdentifier(document.body, "app-palette")) })()
    JS
    raise Capybara::ElementNotFound, "Support Assistant window not live after Back" unless live
  end
end

# E52 — the Customer Support agent's own page, which draws its own window for it
When("Meera opens the Customer Support agent's page") do
  visit support_agent_path(sa_agent)
end

# The About This Agent panel's numbered steps (SupportAgent#long_description)
Then("the agent's page lists what you can ask: {string}") do |titles|
  within("#general-tab") do
    expect(page).to have_css(".agent-section-label", text: /what you can ask/i)
    titles.split(",").map(&:strip).each { |title| expect(page).to have_css(".agent-step-title", text: title) }
  end
end

Then("the Support Assistant opens, ready to type") do
  expect(page).to have_css("##{sa_frame}-question", visible: true, wait: 30)
  expect(page).to have_css("[data-support-assistant-window]", count: 1)
  expect(page.evaluate_script("document.activeElement.id")).to eq("#{sa_frame}-question")
end

# X61 — every fund name in the model's context is one quoted string
Then("the model's fund list shows {string}") do |line|
  expect(@scripted_llm.question_chat.instructions).to include(line)
end

# S-5 L3 — the firm's own credentials, set on its entity settings (encrypted at rest)
Given("the firm's WhatsApp token is {string}") do |value|
  @entity.entity_setting.update!(whatsapp_token: value)
end

Given("the firm's Digio client secret is {string}") do |value|
  @entity.entity_setting.update!(digio_client_secret: value)
end
