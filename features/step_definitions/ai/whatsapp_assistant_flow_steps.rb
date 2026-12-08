# frozen_string_literal: true

# Steps for features/ai/whatsapp_assistant_flow.feature (worked examples W1–W18). They reuse the helpers in
# whatsapp_interactive_options_steps.rb: WATI is stubbed and records what would be sent, and
# GenericChatAgent is stubbed to record what it was asked — except in W3, where the real operation runs
# with a scripted model.

Given("the investor also has funds at {string}") do |name|
  wa_add_manager(name:, funds: ["#{name} Fund I"], assistant: true)
end

# W12 — the fund manager has an LP Assistant, but its WhatsApp switch is off
Given("the investor also has funds at {string}, which has WhatsApp off") do |name|
  wa_add_manager(name:, funds: ["#{name} Fund I"], assistant: true, whatsapp: false)
end

# W3 — the real GenericChatAgent (sessions, provider, persistence); only the LLM is a fake that replies.
# E8 (whatsapp-assistant-trust) — each call's earlier turns (add_message) are kept in @wa_model_history.
Given("the assistant really answers, with a scripted model replying {string}") do |reply|
  wa_script_model(reply)
end

# E20 (whatsapp-assistant-trust) — the same scripted model, replying with a multi-line answer (an Options section)
Given("the assistant really answers, with a scripted model replying:") do |reply|
  wa_script_model(reply)
end

def wa_script_model(reply)
  allow(GenericChatAgent).to receive(:call).and_call_original
  fake_chat = double("RubyLLM chat").as_null_object
  allow(fake_chat).to receive(:ask).and_return(double("response", content: reply))
  allow(fake_chat).to receive(:add_message) do |**message|
    @wa_model_history << message
    fake_chat
  end
  allow(LlmService).to receive(:ruby_llm_chat) do
    @wa_model_history = []
    fake_chat
  end
end

# W14 — the state the removed fund picker left sessions in
Given("the investor's WhatsApp conversation is waiting for a fund to be chosen") do
  agent = SupportAgent.find_by!(entity: @wa_manager, agent_type: "LpAssistantAgent")
  AgentChatSession.create!(analyst: @wa_user, support_agent: agent, channel: "whatsapp", status: "active",
                           wa_state: "awaiting_fund_selection",
                           wa_metadata: { "fund_options" => [{ "text" => "Old Fund", "title" => "Old Fund",
                                                               "value" => { "fund_id" => 0 } }] })
end

# W13 — another job holds this number's inbox lock, as while it waits for the model
Given("the investor's earlier message is still being answered") do
  Sidekiq.redis { |r| r.call("SET", WhatsappInbox.send(:lock_key, @wa_user.phone_with_call_code), "another-job", "EX", 60) }
end

Given("the assistant will answer with {int} paragraphs of {int} characters") do |count, length|
  @wa_answer = (1..count).map { |n| "Paragraph #{n} " + ("x" * (length - "Paragraph #{n} ".length)) }.join("\n\n")
end

Given("the assistant will fail") do
  @wa_assistant_raises = true
end

# W11 — WATI posts a voice note with type "audio" and no text
When("the investor sends a voice note on WhatsApp") do
  wa_inbound(text: nil, type: "audio")
end

# W13 — the other job finishes: the lock goes, and draining answers what waited
When("the earlier answer is sent") do
  Sidekiq.redis { |r| r.call("DEL", WhatsappInbox.send(:lock_key, @wa_user.phone_with_call_code)) }
  WhatsappInbox.drain(@wa_user.phone_with_call_code)
end

# W17 — the same webhook (same message id) posted twice
When("WATI delivers the message {string} twice") do |text|
  id = SecureRandom.hex(6)
  2.times { wa_inbound(text:, id:, whatsappMessageId: "wamid.#{id}") }
end

# W18 — a random number nobody has on a profile, so a reply sent in an earlier run (kept a day in Redis)
# does not hide this one
When("an unregistered number sends {string} on WhatsApp, twice") do |text|
  @wa_unknown_number = "919#{format('%09d', SecureRandom.random_number(1_000_000_000))}"
  2.times { wa_inbound(text:, wa_id: @wa_unknown_number) }
end

Then("the assistant was asked about the investor, with the assistant of {string}") do |name|
  kwargs = @wa_assistant_kwargs.last || raise("The assistant was not asked anything")
  expect(kwargs[:target]).to eq(@wa_user)
  expect(SupportAgent.find(kwargs[:support_agent_id]).entity.name).to eq(name)
  # W3 — always in the WhatsApp conversation the dispatcher keeps
  expect(kwargs[:session_id]).to eq(wa_session.id)
end

Then("the investor receives only the text {string}") do |text|
  sent = @wa_sent[@wa_sent_mark..]
  expect(sent).to eq([{ kind: :text, body: text, to: @wa_user.phone_with_call_code }])
end

Then("the assistant has not been asked anything") do
  expect(@wa_assistant_messages).to be_empty
end

Then("the assistant was asked {int} question(s)") do |count|
  expect(@wa_assistant_messages.size).to eq(count)
end

Then("the assistant was asked, in order:") do |table|
  expect(@wa_assistant_messages).to eq(table.raw.flatten)
end

Then("the investor received {int} answers and no menu") do |count|
  expect(@wa_sent.pluck(:kind)).to eq([:text] * count), "Sent: #{@wa_sent.inspect}"
end

Then("the investor has one WhatsApp conversation") do
  expect(AgentChatSession.where(analyst_id: @wa_user.id, channel: "whatsapp").count).to eq(1)
end

Then("the investor has one WhatsApp conversation, holding both questions and both answers") do
  sessions = AgentChatSession.where(analyst_id: @wa_user.id, channel: "whatsapp")
  expect(sessions.count).to eq(1)
  expect(sessions.first.agent_chat_messages.order(:id).pluck(:role)).to eq(%w[user assistant user assistant])
end

# W16 — every part fits WATI's limit, and together they are the whole answer
Then("the investor receives {int} text messages holding the whole answer") do |count|
  sent = @wa_sent[@wa_sent_mark..]
  expect(sent.pluck(:kind)).to eq([:text] * count)
  # (RSpec's all() matcher is shadowed by Capybara's all() finder in steps)
  sent.each { |message| expect(message[:body].length).to be <= WhatsappResponseFormatter::WATI_MAX_LENGTH }
  expect(sent.pluck(:body).join("\n\n")).to eq(@wa_answer)
end

Then("that number received {int} message(s) saying {string}") do |count, text|
  to_number = @wa_sent.select { |message| message[:to] == @wa_unknown_number }
  expect(to_number.size).to eq(count)
  to_number.each { |message| expect(message[:body]).to include(text) }
end
