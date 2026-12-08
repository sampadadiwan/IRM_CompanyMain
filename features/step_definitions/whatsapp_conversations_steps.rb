# frozen_string_literal: true

# Steps for features/ai/whatsapp_conversations.feature — the fund manager's read-only WhatsApp conversations
# screen (openspec/changes/whatsapp-assistant-trust card ⑥; worked examples H5, H6, E12, X1–X4 in design.md).
# Conversations are set up as rows, the way the dispatcher saves them; every When step drives the real screen.

module WhatsappConversationsHelpers
  # A WhatsApp session with the fund manager's LP Assistant, as the dispatcher leaves it, and its messages.
  # rows: [role, content, kind] — kind "agent_menu" marks a fund-manager menu (WhatsappChatDispatcher::AGENT_MENU_KIND)
  def wac_conversation(agent, user, rows, at: Time.current)
    session = AgentChatSession.create!(support_agent: agent, analyst: user, channel: "whatsapp", wa_state: "active")
    rows.each do |role, content, kind|
      metadata = kind.present? ? { "kind" => kind } : {}
      session.agent_chat_messages.create!(role:, content:, metadata:, channel: "whatsapp")
    end
    # The list orders and filters by when the conversation last moved
    session.update_columns(created_at: at, updated_at: at)
    session
  end

  # Another investor at a fund manager: a login, its family office, the investor record and an approved access
  def wac_investor(first_name, investor_name, manager_name)
    manager = wa_fund_manager(manager_name)
    entity = FactoryBot.create(:entity, entity_type: "Family Office", name: investor_name)
    user = FactoryBot.create(:user, entity:, first_name:)
    investor = FactoryBot.create(:investor, entity: manager, investor_entity: entity, investor_name:)
    FactoryBot.create(:investor_access, entity: manager, investor:, email: user.email, first_name:,
                                        last_name: user.last_name, approved: true)
    user
  end

  # A staff user of the fund manager (fund users start as employees), signed in
  def wac_sign_in_staff(first_name, manager_name, company_admin:)
    @user = FactoryBot.create(:user, entity: wa_fund_manager(manager_name), first_name:)
    @user.add_role(:company_admin) if company_admin
    log_in(@user)
  end

  def wac_open_tab(agent)
    visit support_agent_path(agent)
    click_link "WhatsApp Conversations"
    # The lazy frame has loaded: its stats cards are on screen
    expect(page).to have_css("#whatsapp_conversation_stats", wait: 15)
  end

  def wac_list_investors
    all("#whatsapp_conversations_table tbody tr").map { |row| row.first("td").text.strip }
  end

  # Every SQL query this process runs inside the block (the Capybara server shares it); schema and cached
  # lookups do not count
  def wac_count_queries(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end
end
World(WhatsappConversationsHelpers)

# Background — Priya of Kumar Family Office, chatting with Alpha's LP Assistant; the table is the saved rows
Given("Alpha Capital's LP Assistant has a WhatsApp conversation with Priya of {string}:") do |investor_name, table|
  wa_create_investor
  @wa_investor_entity.update!(name: investor_name)
  wa_add_manager(name: "Alpha Capital", assistant: true)
  @wac_alpha_session = wac_conversation(wa_lp_agent("Alpha Capital"), @wa_user, table.raw)
end

Given("I am Meera, a company admin of {string}") do |manager_name|
  wac_sign_in_staff("Meera", manager_name, company_admin: true)
end

# X1
Given("I am Ravi, a company admin of {string}") do |manager_name|
  wac_sign_in_staff("Ravi", manager_name, company_admin: true)
end

# X2
Given("I am Arjun, an employee of {string} who is not a company admin") do |manager_name|
  wac_sign_in_staff("Arjun", manager_name, company_admin: false)
  expect(@user.has_cached_role?(:company_admin)).to be(false)
end

# X3
Given("I am Priya, the investor") do
  @user = @wa_user
  log_in(@user)
end

# E12 — a conversation older than the default 30-day period
Given("Alpha Capital's LP Assistant also had a WhatsApp conversation {int} days ago with Rohan of {string}") do |days, investor_name|
  rohan = wac_investor("Rohan", investor_name, "Alpha Capital")
  wac_conversation(wa_lp_agent("Alpha Capital"), rohan, [["user", "What did I commit?", nil]], at: days.days.ago)
end

# X4 — Priya's conversation with another fund manager's assistant (a separate session: design D4)
Given("Priya also has a WhatsApp conversation with Beta Partners' LP Assistant, asking {string}") do |question|
  wa_add_manager(name: "Beta Partners", assistant: true)
  @wac_beta_session = wac_conversation(wa_lp_agent("Beta Partners"), @wa_user, [["user", question, nil]])
end

# X7 — a session the dispatcher filed under Alpha (the menu's first choice) while the investor had not picked anyone
Given("Priya also left a WhatsApp conversation at the fund-manager menu, filed under Alpha Capital's LP Assistant:") do |table|
  @wac_menu_session = wac_conversation(wa_lp_agent("Alpha Capital"), @wa_user, table.raw)
  @wac_menu_session.update!(wa_state: "awaiting_agent_selection")
end

# E26, E27 — more rows in the Background's conversation, after its own: [role, content, kind]
Given("Priya's conversation with Alpha Capital goes on:") do |table|
  table.raw.each do |role, content, kind|
    metadata = kind.present? ? { "kind" => kind } : {}
    @wac_alpha_session.agent_chat_messages.create!(role:, content:, metadata:, channel: "whatsapp")
  end
end

# Query budget — more rows, each a different investor
Given("Alpha Capital's LP Assistant has {int} more WhatsApp conversations") do |count|
  count.times do |i|
    user = wac_investor("Investor#{i}", "Family Office #{i}", "Alpha Capital")
    wac_conversation(wa_lp_agent("Alpha Capital"), user, [["user", "Question #{i}", nil], ["assistant", "Answer #{i}", nil]])
  end
end

When("I open the WhatsApp conversations tab of Alpha Capital's LP Assistant") do
  wac_open_tab(wa_lp_agent("Alpha Capital"))
end

When("I open Alpha Capital's LP Assistant") do
  visit support_agent_path(wa_lp_agent("Alpha Capital"))
  expect(page).to have_content(wa_lp_agent("Alpha Capital").name)
end

When("I open the conversation with {string}") do |investor_name|
  within("#whatsapp_conversations_table") { click_link investor_name }
  expect(page).to have_css("#whatsapp_transcript", wait: 15)
end

When("I choose the period {string}") do |label|
  select label, from: "whatsapp_period"
end

When("I search the conversations for {string}") do |term|
  fill_in "search_input", with: term
  find("input#search_input").send_keys(:enter)
end

# X1 — the transcript's URL, typed in by someone it was not meant for
When("I open the link of Priya's conversation with Alpha Capital") do
  visit support_agent_whatsapp_conversation_path(wa_lp_agent("Alpha Capital"), @wac_alpha_session)
end

# X2, X3
When("I open the link of Alpha Capital's WhatsApp conversations list") do
  visit support_agent_whatsapp_conversations_path(wa_lp_agent("Alpha Capital"))
end

# X7 — the link of the conversation nobody took to Alpha
When("I open the link of Priya's conversation left at the fund-manager menu") do
  visit support_agent_whatsapp_conversation_path(wa_lp_agent("Alpha Capital"), @wac_menu_session)
end

# X4 — Beta's session id under Alpha's assistant
When("I open the link of Priya's Beta conversation under Alpha Capital's LP Assistant") do
  visit support_agent_whatsapp_conversation_path(wa_lp_agent("Alpha Capital"), @wac_beta_session)
end

# H5 — | investor | user's first name | messages | last message |
Then("the conversations list has these rows:") do |table|
  rows = all("#whatsapp_conversations_table tbody tr", minimum: 1).map { |row| row.all("td").map { |cell| cell.text.strip } }
  expect(rows.size).to eq(table.raw.size)
  table.raw.zip(rows).each do |(investor, user, messages, last), cells|
    expect(cells[0]).to eq(investor)
    expect(cells[1]).to start_with(user)
    expect(cells[3]).to eq(messages)
    expect(cells[4]).to eq(last)
  end
end

Then("the WhatsApp conversation cards show {int} conversation(s), {int} messages and {int} investor(s)") do |conversations, messages, investors|
  cards = all("#whatsapp_conversation_stats .card").to_h { |card| [card.find(".card-subtitle").text.strip, card.find("h2").text.strip] }
  expect(cards).to eq("Conversations" => conversations.to_s, "Messages" => messages.to_s, "Investors" => investors.to_s)
end

# H6 — the content of each bubble, top to bottom
Then("the transcript shows, in order:") do |table|
  # Each row's own text: a question's bubble, an answer's body, or an event line's text (not its time)
  shown = all("#whatsapp_transcript [id^='agent_chat_message_']").map do |row|
    row.first(".aic-question, [data-ai-chat-answer-body], [data-transcript-text]", minimum: 1).text.strip
  end
  expect(shown).to eq(table.raw.map(&:first))
end

Then("the transcript does not show {string}") do |text|
  expect(find("#whatsapp_transcript")).not_to have_content(text)
end

Then("Priya's WhatsApp number is shown with only its last 4 digits") do
  expect(page).to have_content("+#{@wa_user.call_code} ••••••#{@wa_user.phone.to_s.last(4)}")
  expect(page).not_to have_content(@wa_user.phone.to_s)
end

Then("the conversations list shows only {string}") do |investor_name|
  expect(page).to have_css("#whatsapp_conversations_table tbody tr", count: 1, wait: 15)
  expect(wac_list_investors).to eq([investor_name])
end

Then("the conversations list shows {string} and {string}") do |first, second|
  expect(page).to have_css("#whatsapp_conversations_table tbody tr", count: 2, wait: 15)
  expect(wac_list_investors).to contain_exactly(first, second)
end

Then("there is no WhatsApp conversations tab") do
  expect(page).not_to have_link("WhatsApp Conversations")
end

# X1–X4 — sent away with "Access Denied", and nothing of any transcript on the page
Then("I am refused and see none of the conversation") do
  expect(page).to have_content("Access Denied", wait: 15)
  expect(page).not_to have_css("#whatsapp_transcript")
  expect(page).not_to have_css("#whatsapp_conversations_table")
  expect(page).not_to have_content("How many funds am I invested in?")
end

# "I do not see {string}" comes from financial_statement_steps.rb

# design.md › Query budget — the tab's own request, from the click until its table is on screen
Then("opening the WhatsApp conversations tab runs at most {int} database queries") do |budget|
  agent = wa_lp_agent("Alpha Capital")
  visit support_agent_path(agent)
  expect(page).to have_link("WhatsApp Conversations")
  count = wac_count_queries do
    click_link "WhatsApp Conversations"
    expect(page).to have_css("#whatsapp_conversations_table tbody tr", count: 9, wait: 15)
  end
  puts "WhatsApp conversations tab: #{count} queries (budget #{budget})"
  expect(count).to be <= budget, "WhatsApp conversations tab: #{count} queries, budget #{budget}"
end

# E21 (whatsapp-assistant-trust) — an answer that linked a statement, and the "📎" row the bot sent it as
Given("Priya's conversation with Alpha Capital also has a statement sent with an answer") do
  manager = Entity.find_by!(name: "Alpha Capital")
  @wa_document = wa_fund_document(FactoryBot.create(:fund, entity: manager, name: "Alpha Fund I"), "SOA 2025")
  @wac_alpha_session.agent_chat_messages.create!(
    role: "assistant", channel: "whatsapp",
    content: "Here is your statement: [SOA 2025](#{wa_presigned_url(@wa_document)})\n\n## Options\n- Show all my statements\n- Show my commitments"
  )
  @wac_alpha_session.agent_chat_messages.create!(
    role: "whatsapp_out", channel: "whatsapp", content: "📎 SOA 2025",
    metadata: { "kind" => WhatsappChatDispatcher::DOCUMENT_KIND, "document_id" => @wa_document.id, "attached" => true }
  )
end

Then("the transcript links {string} to the document's page") do |name|
  expect(find("#whatsapp_transcript")).to have_link(name, href: document_path(@wa_document))
end

Then("the transcript shows {string}") do |text|
  expect(find("#whatsapp_transcript")).to have_content(text)
end

# The answer's Options, shown as the buttons the investor saw
Then("the transcript offers the buttons {string} and {string}") do |first, second|
  within("#whatsapp_transcript [data-role='buttons-offered']") do
    expect(page).to have_css(".btn", text: first)
    expect(page).to have_css(".btn", text: second)
  end
end
