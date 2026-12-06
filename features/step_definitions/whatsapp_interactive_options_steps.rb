# frozen_string_literal: true

# Steps for features/ai/whatsapp_interactive_options.feature — the WhatsApp chat's choices sent as
# WATI reply buttons / lists (openspec/changes/whatsapp-interactive-options) — and for
# features/ai/whatsapp_assistant_flow.feature (see whatsapp_assistant_flow_steps.rb).
#
# Inbound messages go through WhatsappAgentJob, as a WATI webhook would deliver them. WATI is
# never called: WhatsappGeneralNotification's senders are stubbed to record what would be sent,
# and GenericChatAgent is stubbed to return a set answer and record what the investor asked.

module WhatsappInteractiveOptionsHelpers
  def wa_stub_wati_and_assistant
    @wa_sent = []
    @wa_refuse_interactive = false
    @wa_assistant_messages = []
    @wa_assistant_kwargs = []
    @wa_answer = "Here you go."
    @wa_assistant_raises = false

    # Every message records who it went to, so a reply to an unregistered number can be checked (W18)
    allow(WhatsappGeneralNotification).to receive(:send_session_message) do |params, **|
      @wa_sent << { kind: :text, body: params[:message], to: params[:whatsapp_number] }
      "{}"
    end
    allow(WhatsappGeneralNotification).to receive(:send_interactive_buttons) do |params, **|
      next false if @wa_refuse_interactive

      @wa_sent << { kind: :buttons, body: params[:body], buttons: params[:buttons].pluck(:text), to: params[:whatsapp_number] }
      true
    end
    allow(WhatsappGeneralNotification).to receive(:send_interactive_list) do |params, **|
      next false if @wa_refuse_interactive

      @wa_sent << { kind: :list, body: params[:body], button_text: params[:button_text], rows: params[:rows],
                    to: params[:whatsapp_number] }
      true
    end
    # E21 (whatsapp-assistant-trust) — a document sent as an attachment; E22 — @wa_refuse_file makes WATI refuse it
    @wa_refuse_file = false
    allow(WhatsappGeneralNotification).to receive(:send_session_file) do |params, **|
      next false if @wa_refuse_file

      @wa_sent << { kind: :file, caption: params[:caption], filename: params[:filename], bytes: params[:data].to_s.bytesize,
                    to: params[:whatsapp_number] }
      true
    end
    allow(GenericChatAgent).to receive(:call) do |**kwargs|
      raise "LLM provider timed out" if @wa_assistant_raises

      @wa_assistant_messages << kwargs[:user_message]
      @wa_assistant_kwargs << kwargs
      { ai_response: @wa_answer }
    end
  end

  # Priya, of a family office, with no fund manager yet. Her own WhatsApp switch is on: only then does the
  # assistant answer her number (whatsapp-assistant-trust, design D1).
  def wa_create_investor
    wa_stub_wati_and_assistant
    @wa_investor_entity = FactoryBot.create(:entity, entity_type: "Family Office")
    @wa_user = FactoryBot.create(:user, entity: @wa_investor_entity, first_name: "Priya", call_code: "91",
                                        phone: FactoryBot.dialable_phone_for("91"), whatsapp_enabled: true)
  end

  # A fund manager with an LLM key (and WhatsApp on, unless whatsapp: false), Priya's family office
  # as its investor, Priya's approved access, the given funds, and — with assistant: true — an LP
  # Assistant with chat on. The first one added is @wa_manager.
  def wa_add_manager(name: nil, funds: [], whatsapp: true, assistant: false)
    manager = FactoryBot.create(:entity, entity_type: "Investment Fund", **(name ? { name: } : {}))
    manager.permissions.set(:enable_whatsapp) if whatsapp
    manager.save!
    manager.entity_setting.update!(openai_api_key: "sk-test")

    investor = FactoryBot.create(:investor, entity: manager, investor_entity: @wa_investor_entity,
                                            investor_name: @wa_investor_entity.name)
    FactoryBot.create(:investor_access, entity: manager, investor:, email: @wa_user.email,
                                        first_name: @wa_user.first_name, last_name: @wa_user.last_name, approved: true)
    funds.each do |fund_name|
      fund = FactoryBot.create(:fund, entity: manager, name: fund_name)
      AccessRight.create!(entity: manager, owner: fund, access_to_investor_id: investor.id, notify: false)
    end
    wa_create_assistant("LpAssistantAgent", manager) if assistant

    @wa_manager ||= manager
    @wa_investor ||= investor
    manager
  end

  # A fund manager with WhatsApp on and an LLM key, a family-office investor in it, and Priya, who
  # has approved access and the given funds
  def wa_create_investor_with_funds(names)
    wa_create_investor
    wa_add_manager(funds: names)
  end

  def wa_create_assistant(agent_type, manager = @wa_manager)
    SupportAgent.create!(entity: manager, name: agent_type.titleize.truncate(30), agent_type:, enabled: true,
                         llm_model: "gpt-test", json_fields: { "chat_config" => { "enabled" => true } })
  end

  # One inbound WATI webhook for Priya, processed the way production processes it
  def wa_inbound(text:, wa_id: nil, **reply)
    params = { id: SecureRandom.hex(6), eventType: "message", owner: false,
               waId: wa_id || "#{@wa_user.call_code}#{@wa_user.phone}", conversationId: "conv-1", text: }.merge(reply)
    @wa_sent_mark = @wa_sent.size
    wa_scan_for_n_plus_one { WhatsappAgentJob.perform_now(params.to_json) }
  end

  # PROSOPITE=1 — config/initializers/prosopite.rb scans controller actions only, and the WhatsApp chat runs
  # in a job, so the job is scanned here (whatsapp-assistant-trust tasks: the phase gate's N+1 check)
  def wa_scan_for_n_plus_one(&)
    return yield unless defined?(Prosopite) && ENV["PROSOPITE"].present?

    Prosopite.scan(&)
  end

  def wa_session
    AgentChatSession.where(analyst_id: @wa_user.id, channel: "whatsapp").order(:updated_at).last
  end

  def wa_last_message
    @wa_sent.last || raise("Nothing was sent on WhatsApp")
  end
end
World(WhatsappInteractiveOptionsHelpers)

Given("a WhatsApp investor with access to these funds:") do |table|
  wa_create_investor_with_funds(table.raw.flatten)
end

Given("a WhatsApp investor with funds at these fund managers:") do |table|
  wa_create_investor
  table.raw.flatten.each { |name| wa_add_manager(name:, funds: ["#{name} Fund I"], assistant: true) }
end

Given("a WhatsApp investor with funds at {int} fund managers") do |count|
  wa_create_investor
  (1..count).each { |n| wa_add_manager(name: format("Manager %02d", n), funds: ["Fund #{n}"], assistant: true) }
end

Given("the fund manager has an investment assistant on WhatsApp") do
  wa_create_assistant("LpAssistantAgent")
end

Given("the fund manager has a platform support assistant on WhatsApp") do
  wa_create_assistant("CustomerSupportAgent")
  # add-support-assistant — WhatsApp offers the Customer Support assistant only behind its gate (X11)
  enable_support_assistant!(@wa_manager)
end

Given("WATI refuses interactive messages") do
  @wa_refuse_interactive = true
  allow(Rails.logger).to receive(:warn).and_call_original
end

When("the investor sends {string} on WhatsApp") do |text|
  wa_inbound(text:)
end

When("the investor taps {string} in the list") do |title|
  wa_inbound(text: title, listReply: { title:, description: nil })
end

When("the investor taps {string} in the list, with no text in the message") do |title|
  wa_inbound(text: "", listReply: { title:, description: nil })
end

When("the investor taps the button {string}") do |title|
  wa_inbound(text: title, interactiveButtonReply: { title: })
end

Then("the investor receives the buttons:") do |table|
  expect(wa_last_message[:kind]).to eq(:buttons), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:buttons]).to match_array(table.raw.flatten)
end

Then("the buttons' message says {string}") do |text|
  expect(wa_last_message[:body]).to include(text)
end

Then("the investor receives a list {string} with these rows:") do |button_text, table|
  expect(wa_last_message[:kind]).to eq(:list), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:button_text]).to eq(button_text)
  expected = table.hashes.map { |row| { title: row["title"], description: row["description"].presence }.compact }
  expect(wa_last_message[:rows]).to match_array(expected)
end

Then("the investor receives a list {string} whose row titles are all different") do |button_text|
  expect(wa_last_message[:kind]).to eq(:list), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:button_text]).to eq(button_text)
  titles = wa_last_message[:rows].pluck(:title)
  expect(titles.map(&:downcase).uniq.size).to eq(titles.size), "Titles repeat: #{titles.inspect}"
  expect(titles.map(&:length).max).to be <= WhatsappOptions::ROW_TITLE_LIMIT
end

Then("the investor receives the text {string}") do |text|
  expect(wa_last_message[:kind]).to eq(:text), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:body]).to eq(text)
end

Then("the investor receives a text with the numbered fund managers 1 to {int}, ending {string}") do |count, ending|
  expect(wa_last_message[:kind]).to eq(:text), "Last message was #{wa_last_message.inspect}"
  body = wa_last_message[:body]
  (1..count).each { |n| expect(body).to match(/^#{n} - Manager \d{2}$/) }
  expect(body).not_to match(/^#{count + 1} - /)
  expect(body).to end_with(ending)
end

Then("the investor receives a text starting {string} with the numbered choices, ending {string}") do |start, ending|
  expect(wa_last_message[:kind]).to eq(:text), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:body]).to start_with(start)
  expect(wa_last_message[:body]).to match(/^1 - /)
  expect(wa_last_message[:body]).to end_with(ending)
end

Then("the investor is chatting with the investment assistant of {string}") do |name|
  expect(wa_session.wa_state).to eq("active")
  expect(wa_session.support_agent.agent_type).to eq("LpAssistantAgent")
  expect(wa_session.support_agent.entity.name).to eq(name)
end

Then("a refused interactive message is logged") do
  expect(Rails.logger).to have_received(:warn).with(/interactive send failed user=#{@wa_user.id} form=list/)
end

# ── Phase 2: choices offered by the assistant ──────────────────────────────────────────────

Given("the investor is chatting with the investment assistant") do
  wa_create_investor
  wa_add_manager(name: "Alpha Capital", funds: ["Fund 1 (INR)"], assistant: true)
  wa_inbound(text: "hi")
  expect(wa_last_message[:kind]).to eq(:buttons), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:body]).to include("*Alpha Capital*")
end

# features/ai/support_assistant/unchanged_chats.feature (H34) names the fund; there is no fund picker any more
# (whatsapp-assistant-flow), so the fund is simply one the investor holds at the fund manager
Given("the investor is chatting with the investment assistant about the fund {string}") do |name|
  wa_create_investor
  wa_add_manager(name: "Alpha Capital", funds: [name], assistant: true)
  wa_inbound(text: "hi")
  expect(wa_last_message[:body]).to include("*Alpha Capital*")
end

Given("the assistant will answer:") do |answer|
  @wa_answer = answer
end

Given("the assistant will answer {string}") do |answer|
  @wa_answer = answer
end

Then("the buttons' message is:") do |text|
  expect(wa_last_message[:body]).to eq(text)
end

Then("the assistant receives {string}") do |text|
  expect(@wa_assistant_messages.last).to eq(text)
end

Then("the investor receives the text:") do |text|
  expect(wa_last_message[:kind]).to eq(:text), "Last message was #{wa_last_message.inspect}"
  expect(wa_last_message[:body]).to eq(text)
end

Then("no buttons or list were sent for that message") do
  sent = @wa_sent[@wa_sent_mark..]
  expect(sent.pluck(:kind).uniq).to eq([:text])
end

# E11 — the prompt built for each channel, with the LLM replaced by a fake chat that records it
Given("a platform support assistant and one of its users") do
  @wa_manager = FactoryBot.create(:entity, entity_type: "Investment Fund")
  @wa_support_agent = SupportAgent.create!(entity: @wa_manager, name: "Platform support", agent_type: "CustomerSupportAgent",
                                           enabled: true, llm_model: "gpt-test", json_fields: { "chat_config" => { "enabled" => true } })
  @wa_user = FactoryBot.create(:user, entity: @wa_manager)
  @wa_prompts = []
  fake_chat = double("RubyLLM chat").as_null_object
  allow(fake_chat).to receive(:with_instructions) do |text|
    @wa_prompts << text
    fake_chat
  end
  allow(fake_chat).to receive(:ask).and_return(double("response", content: "Hello"))
  allow(LlmService).to receive(:ruby_llm_chat).and_return(fake_chat)
end

When("the assistant answers a question in the {string} chat") do |channel|
  @wa_prompts.clear
  GenericChatAgent.call(support_agent_id: @wa_support_agent.id, analyst_id: @wa_user.id, target: @wa_support_agent,
                        user_message: "How do I upload a document?", channel:)
end

# Every LLM chat the answer used (the agent's, and any answer-quality judge after it) is recorded
Then("its prompt has the WhatsApp options rule") do
  expect(@wa_prompts.any? { |prompt| prompt.include?(WhatsappOptions::INSTRUCTIONS) }).to be(true)
end

Then("its prompt does not have the WhatsApp options rule") do
  expect(@wa_prompts).to be_present
  expect(@wa_prompts.none? { |prompt| prompt.include?("## Options") }).to be(true)
end
