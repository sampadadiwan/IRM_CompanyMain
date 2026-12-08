# frozen_string_literal: true

# Steps for features/ai/whatsapp_assistant_trust.feature (openspec/changes/whatsapp-assistant-trust, worked
# examples H/E/X in design.md). They reuse the helpers in whatsapp_interactive_options_steps.rb: WATI is stubbed
# and records what would be sent; GenericChatAgent is stubbed to record what it was asked.

module WhatsappAssistantTrustHelpers
  # A second login on Priya's number — another email, in her own name (design D2). It starts with no access;
  # wa_add_access gives it some.
  def wa_add_second_login(whatsapp: true)
    entity = FactoryBot.create(:entity, entity_type: "Family Office", name: "Priya Sharma")
    @wa_login2 = FactoryBot.create(:user, entity:, first_name: "Priya", last_name: "Sharma",
                                          call_code: @wa_user.call_code, phone: @wa_user.phone, whatsapp_enabled: whatsapp)
  end

  # A fund manager by name — the one already set up, or a new one with WhatsApp on, an LLM key and an LP
  # Assistant with chat on
  def wa_fund_manager(name)
    Entity.find_by(name:) || FactoryBot.create(:entity, entity_type: "Investment Fund", name:).tap do |manager|
      manager.permissions.set(:enable_whatsapp)
      manager.save!
      manager.entity_setting.update!(openai_api_key: "sk-test")
      wa_create_assistant("LpAssistantAgent", manager)
    end
  end

  # An approved investor access for the login at the fund manager, through an investor for the login's own entity
  def wa_give_access(user, manager_name)
    manager = wa_fund_manager(manager_name)
    investor = Investor.find_by(entity: manager, investor_entity: user.entity) ||
               FactoryBot.create(:investor, entity: manager, investor_entity: user.entity, investor_name: user.entity.name)
    FactoryBot.create(:investor_access, entity: manager, investor:, email: user.email, first_name: user.first_name,
                                        last_name: user.last_name, approved: true)
  end

  def wa_lp_agent(manager_name)
    SupportAgent.find_by!(entity: Entity.find_by!(name: manager_name), agent_type: "LpAssistantAgent")
  end
end
World(WhatsappAssistantTrustHelpers)

# E1 — the login's own switch (users.whatsapp_enabled)
Given("the investor's WhatsApp is turned off in their profile") do
  @wa_user.update!(whatsapp_enabled: false)
end

# E14 — the notice setting on the investor access, not the user's switch
Given("the investor's access at {string} has WhatsApp off") do |name|
  manager = Entity.find_by!(name:)
  InvestorAccess.where(entity: manager, email: @wa_user.email).update_all(whatsapp_enabled: false)
end

# E13 — another login with the same phone (and WhatsApp on)
Given("the investor has a second login on the same number") do
  wa_add_second_login
end

Then("the investor receives only the text:") do |text|
  sent = @wa_sent[@wa_sent_mark..]
  expect(sent).to eq([{ kind: :text, body: text, to: @wa_user.phone_with_call_code }])
end

# E6 — STOP stores nothing
Then("the investor's WhatsApp is still switched on") do
  expect(@wa_user.reload.whatsapp_enabled).to be(true)
end

# H2, H3 — the second login, in Priya's own name, with an approved access at the fund manager
Given("the investor has a second login on the same number, with funds at {string}") do |name|
  wa_add_second_login
  wa_give_access(@wa_login2, name)
end

# E2 — the same, with that login's own WhatsApp switch off
Given("the investor has a second login on the same number, with WhatsApp off and funds at {string}") do |name|
  wa_add_second_login(whatsapp: false)
  wa_give_access(@wa_login2, name)
end

# H3 — the first login's investor gets a recognisable name (the factory's is random)
Given("the investor's first login is for {string}") do |name|
  @wa_investor_entity.update!(name:)
  Investor.where(investor_entity: @wa_investor_entity).update_all(investor_name: name)
end

# X5 — an answered conversation with Alpha's assistant
Given("the investor is chatting with the investment assistant of {string} on WhatsApp") do |name|
  wa_inbound(text: "What is my commitment?")
  expect(wa_session.support_agent.entity.name).to eq(name)
  @wa_assistant_messages.clear
end

# X5 — the fund manager revokes the access (approval taken away)
Given("the investor's access at {string} is revoked") do |name|
  InvestorAccess.where(entity: Entity.find_by!(name:), email: @wa_user.email).update_all(approved: false)
end

# E3, E5, E10 — questions already counted today for Priya at the fund manager's assistant
Given("the investor has asked {int} questions today at {string}") do |count, name|
  agent = wa_lp_agent(name)
  count.times { SupportAssistantLimits.count_question(@wa_user, agent) }
end

When("the investor sends a question of {int} characters on WhatsApp") do |length|
  wa_inbound(text: "Q" * length)
end

Then("the assistant was asked about the second login, with the assistant of {string}") do |name|
  kwargs = @wa_assistant_kwargs.last || raise("The assistant was not asked anything")
  expect(kwargs[:target]).to eq(@wa_login2)
  expect(kwargs[:analyst_id]).to eq(@wa_login2.id)
  expect(SupportAgent.find(kwargs[:support_agent_id]).entity.name).to eq(name)
end

Then("the buttons' message ends {string}") do |ending|
  expect(wa_last_message[:kind]).to eq(:buttons)
  expect(wa_last_message[:body]).to end_with(ending)
end

# E5 — none of the replies was the daily-limit refusal
Then("no message mentioned the daily limit") do
  expect(@wa_sent.pluck(:body).join("\n")).not_to include(SupportAssistantLimits::DAILY_LIMIT_REACHED)
end

# H4, E11 — the WhatsApp conversation with the fund manager's assistant, row by row: the role, and text the row
# contains (a bot menu is long; the row only has to contain the given text)
Then("the investor's WhatsApp conversation with {string} holds, in order:") do |name, table|
  sessions = AgentChatSession.where(channel: "whatsapp", support_agent: wa_lp_agent(name))
  expect(sessions.count).to eq(1)
  rows = sessions.first.agent_chat_messages.order(:id).pluck(:role, :content)
  expect(rows.map(&:first)).to eq(table.raw.map(&:first)), "Rows: #{rows.inspect}"
  rows.zip(table.raw).each { |(_, content), (_, text)| expect(content).to include(text) }
end

# E11 — whose conversation it is
Then("the investor's WhatsApp conversation with {string} is the second login's") do |name|
  session = AgentChatSession.find_by!(channel: "whatsapp", support_agent: wa_lp_agent(name))
  expect(session.analyst).to eq(@wa_login2)
end

# E9 — saved once, and before the menu
Then("the question {string} is saved once, before the menu") do |question|
  rows = AgentChatMessage.joins(:agent_chat_session).where(agent_chat_sessions: { channel: "whatsapp" }).order(:id)
  questions = rows.where(content: question)
  expect(questions.count).to eq(1)
  menu = rows.where(role: "whatsapp_out").find { |row| row.metadata["kind"] == "agent_menu" }
  expect(questions.first.id).to be < menu.id
end

# E8 — what the model was given as earlier turns on the last question (role and content)
Then("the model was given only these earlier turns:") do |table|
  expect(@wa_model_history.map { |message| [message[:role].to_s, message[:content]] }).to eq(table.raw)
end

# E20 — the question the assistant was asked last, as saved (the full suggestion, not the cut button title)
Then("the last question saved is {string}") do |text|
  expect(AgentChatMessage.where(role: "user").order(:id).last&.content).to eq(text)
end

# ─── Documents in answers (E21, E22, X6) ────────────────────────────────────────────────────────

# A fund document, as build_fund_document makes it for the LP Assistant's tool scenarios, uploaded by the fund
# manager's own staff
def wa_fund_document(fund, name)
  @user = FactoryBot.create(:user, entity: fund.entity)
  build_fund_document(name:, fund:)
end

# The answer's link as DocumentUrlTool makes it: a presigned S3 URL whose path is the document's file key
def wa_presigned_url(document)
  path = document.file.id.split("/").map { |part| ERB::Util.url_encode(part) }.join("/")
  "https://s3.ap-south-1.amazonaws.com/docs-test/#{path}?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Expires=900&X-Amz-Signature=abc123"
end

def wa_sent_since_inbound
  @wa_sent.drop(@wa_sent_mark)
end

Given("Priya's fund {string} has the document {string}") do |fund_name, name|
  @wa_document = wa_fund_document(Fund.find_by!(name: fund_name), name)
end

Given("another fund manager's fund has the document {string}") do |name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Gamma Ventures")
  @wa_document = wa_fund_document(FactoryBot.create(:fund, entity: other, name: "Gamma Fund"), name)
end

Given("the assistant answers with a link to that document") do
  @wa_answer = "Here is your latest statement.\n\n[#{@wa_document.name}](#{wa_presigned_url(@wa_document)})\n\n" \
               "The link is valid for ~15 minutes."
end

Given("WATI refuses attachments") do
  @wa_refuse_file = true
end

Then("the investor receives the document {string} as an attachment, before the answer") do |name|
  sent = wa_sent_since_inbound
  at = sent.index { |message| message[:kind] == :file }
  expect(at).not_to be_nil, "Sent: #{sent.inspect}"
  expect(sent[at]).to include(caption: name)
  expect(sent[at][:bytes]).to be_positive
  expect(sent.drop(at + 1).map { |message| message[:body].to_s }.join).to include("Here is your latest statement.")
end

Then("the investor receives no attachment") do
  expect(wa_sent_since_inbound.pluck(:kind)).not_to include(:file)
end

Then("the WhatsApp answer says {string}") do |text|
  expect(wa_sent_since_inbound.map { |message| message[:body].to_s }.join("\n")).to include(text)
end

Then("the answer gives the document's page in CapHive") do
  page_url = Rails.application.routes.url_helpers.document_url(@wa_document, protocol: "http")
  expect(wa_sent_since_inbound.map { |message| message[:body].to_s }.join("\n")).to include("📎 *#{@wa_document.name}*: #{page_url}")
end

Then("no WhatsApp message holds the S3 link") do
  bodies = @wa_sent.map { |message| message[:body].to_s }.join("\n")
  expect(bodies).not_to include("amazonaws")
  expect(bodies).not_to include("X-Amz")
end

Then("the transcript row {string} says the document was {string}") do |name, how|
  row = AgentChatMessage.where(role: "whatsapp_out").order(:id).last
  expect(row.content).to eq("📎 #{name}")
  expect(row.metadata).to include("kind" => "document", "document_id" => @wa_document.id, "attached" => (how == "attached"))
end

# E21 — the file is named after the document, not the stored upload ("CapitalCommitment-394.pdf")
Then("the attachment is named {string}") do |filename|
  expect(wa_sent_since_inbound.find { |message| message[:kind] == :file }).to include(filename:)
end

# E21 — no line about how long "the link" lasts once the file is sent
Then("the WhatsApp answer does not say {string}") do |text|
  expect(wa_sent_since_inbound.map { |message| message[:body].to_s }.join("\n")).not_to include(text)
end

# E23 — an answer listing several documents, each as DocumentUrlTool links it
Given("Priya's fund {string} has {int} statements, and the assistant lists them all") do |fund_name, count|
  fund = Fund.find_by!(name: fund_name)
  @wa_documents = (1..count).map { |n| wa_fund_document(fund, "SOA Q#{n}") }
  @wa_answer = "You have #{count} statements:\n\n" +
               @wa_documents.map { |document| "- [#{document.name}](#{wa_presigned_url(document)})" }.join("\n")
end

Then("each statement is a CapHive link in the answer") do
  bodies = wa_sent_since_inbound.map { |message| message[:body].to_s }.join("\n")
  @wa_documents.each do |document|
    expect(bodies).to include("📎 *#{document.name}*: #{Rails.application.routes.url_helpers.document_url(document, protocol: 'http')}")
  end
end

Then("the investor receives {int} attachments") do |count|
  expect(wa_sent_since_inbound.count { |message| message[:kind] == :file }).to eq(count)
end

# ─── A conversation that went quiet (E24, E25) ───────────────────────────────────────────────────

# E24, E25 — past WhatsappChatDispatcher::SESSION_TIMEOUT: the next message starts a new conversation
When("the WhatsApp conversation goes quiet for {int} minutes") do |minutes|
  logins = [@wa_user, @wa_login2].compact.map(&:id)
  AgentChatSession.where(analyst_id: logins, channel: "whatsapp").update_all(updated_at: minutes.minutes.ago)
end

# E25 — the full question, saved in a conversation with the fund manager whose answer offered it
Then("the last question saved is {string}, in the conversation with {string}") do |text, name|
  question = AgentChatMessage.where(role: "user").order(:id).last
  expect(question&.content).to eq(text)
  expect(question.agent_chat_session.support_agent).to eq(wa_lp_agent(name))
end

# E25 — no menu was left waiting for a choice (the tap did not open one)
Then("the investor has no WhatsApp conversation left at the fund-manager menu") do
  logins = [@wa_user, @wa_login2].compact.map(&:id)
  expect(AgentChatSession.where(analyst_id: logins, channel: "whatsapp", wa_state: "awaiting_agent_selection")).not_to exist
end
