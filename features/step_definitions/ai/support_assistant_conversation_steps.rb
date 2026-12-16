# frozen_string_literal: true

# Steps for features/ai/support_assistant/conversations.feature: a conversation as a PDF (H47), its link opened by a
# colleague (H48, X75, X76), deleted (H49, E60), one topic per chat (H50) and the model that answers (H51, X77).
# Everything is done in the browser as each person would: the window's own icons, the confirm popup, the shared
# page's buttons. Downloads are caught with Playwright and read with PDF::Reader.

module SupportAssistantConversationSteps
  # Everyone in the scenario by full name: Meera, her colleagues, and the other firm's user
  def conv_person(name)
    people = { @user.full_name => @user }.merge(@conv_people.to_h)
    people[@other_user.full_name] = @other_user if @other_user
    people.fetch(name) { raise "No one called #{name} in this scenario" }
  end

  # Signs the browser in as this person, unless they are the one signed in now
  def conv_sign_in(user)
    @conv_signed_in ||= @other_user || @user
    return if @conv_signed_in == user

    logout(:user)
    log_in(user)
    @conv_signed_in = user
  end

  # Clicks the element that starts a download and reads the PDF it gives
  def conv_download_pdf(selector)
    path = Rails.root.join("tmp/conversation_#{ENV.fetch('TEST_ENV_NUMBER', '')}_#{SecureRandom.hex(4)}.pdf")
    page.driver.with_playwright_page do |pw|
      download = pw.expect_download { pw.locator(selector).click }
      download.save_as(path.to_s)
    end
    @conversation_pdf = PDF::Reader.new(path.to_s).pages.map(&:text).join("\n").squish
  ensure
    FileUtils.rm_f(path) if path
  end

  # A user of Golden Angels with these roles, allowed the Support Assistant (its role list holds both)
  def conv_colleague(name, roles)
    first_name, last_name = name.split(" ", 2)
    user = FactoryBot.create(:user, entity: @entity, first_name:, last_name:)
    roles.each { |role| user.add_role(role) }
    (@conv_people ||= {})[name] = user
  end
end
World(SupportAssistantConversationSteps)

# A Summary, Key figures and a link to the fund, after one lookup so the answer has a step to show
Given("the model will answer with a summary, key figures and a link to Golden Angels Fund I") do
  @scripted_llm.answer = <<~MD
    ## Summary
    The unfunded amount is the commitment less everything called so far, so it is zero once the whole commitment is called.

    ## Key figures
    - **Committed:** ₹1,20,00,000
    - **Called:** ₹1,20,00,000

    ## Details
    See [Golden Angels Fund I](/funds/#{@fund.id}).
  MD
  step 'the model will look up "list_funds"'
end

Given("{string} is a company admin at Golden Angels with the Support Assistant on") do |name|
  conv_colleague(name, %i[company_admin employee])
end

# X75 — an employee sees a fund only through an access right; Priya has none
Given("{string} is an employee at Golden Angels with no access to Golden Angels Fund I and the Support Assistant on") do |name|
  conv_colleague(name, %i[employee])
end

# H51 — a provider's key on the firm's settings is what puts its models in the list
Given("Golden Angels is set up for {string}") do |provider_label|
  provider = LlmModels::PROVIDERS.values.find { |p| p[:label] == provider_label } || raise("No provider #{provider_label}")
  @entity.entity_setting.update!(provider[:key_field] => "test-key")
end

# ---- The window's icons ----------------------------------------------------------------------------------

When("Meera downloads the Support Assistant conversation as a PDF") do
  sa_open_window
  conv_download_pdf("##{sa_frame}-download")
end

# The Copy link icon, then what it copied: the address it copies sits beside it
When("Meera copies the Support Assistant conversation's link") do
  sa_open_window
  find("##{sa_frame}-copy-link").click
  @conversation_link = find("##{sa_frame} [data-clipboard-target='source']", visible: :all).text(:all).strip
  expect(@conversation_link).to end_with("/transcript")
end

# H49 — the trash icon, then Proceed in the app's confirm popup
When("Meera deletes the open Support Assistant conversation") do
  sa_open_window
  find("##{sa_frame}-delete").click
  within("#confirmModal") { find("#confirm_proceed").click }
  expect(page).to have_no_css("##{sa_frame}-delete", wait: 30)
end

Then("the Support Assistant window is on a new conversation") do
  expect(page).to have_css("##{sa_frame}-question")
  expect(page).to have_no_css("##{sa_frame}-download")
  expect(page).to have_no_css("##{sa_frame}-thread-items .aic-question")
end

Then("the deleted conversation is kept with its {int} messages") do |count|
  session = AgentChatSession.where(support_agent: sa_agent, analyst: @user).order(:id).last
  expect(session.deleted_at).to be_present
  expect(session.agent_chat_messages.count).to eq(count)
end

Then("the Support Assistant says {string}") do |text|
  expect(page).to have_css("##{sa_frame}-one-topic-hint", text:)
end

When("Meera follows the hint to start a new chat") do
  find("##{sa_frame}-hint-new-chat").click
end

# ---- The shared page -------------------------------------------------------------------------------------

When(/^([A-Z][a-z]+(?: [A-Z][a-z]+)?) opens the copied conversation link$/) do |name|
  person = name == "Meera" ? @user : conv_person(name)
  conv_sign_in(person)
  visit @conversation_link
end

Then("the shared conversation shows {string}") do |text|
  expect(page).to have_css("#transcript-thread", text:)
end

Then("the shared conversation says {string}") do |text|
  expect(page).to have_css("#transcript-notice", text:)
end

Then("the shared conversation has no question box") do
  expect(page).to have_no_css("textarea")
end

Then("the shared conversation is refused") do
  expect(page).to have_no_css("#transcript-thread")
  expect(page).to have_no_content("Why is my unfunded zero?")
end

When(/^([A-Z][a-z]+ [A-Z][a-z]+) downloads the shared conversation as a PDF$/) do |_name|
  conv_download_pdf("#transcript-download")
end

Then("the conversation PDF reads {string}") do |text|
  expect(@conversation_pdf).to include(text)
end

# ---- The model ------------------------------------------------------------------------------------------

Then("the Support Assistant's model is {string}") do |label|
  expect(page).to have_select("#{sa_frame}-model-select", selected: label)
end

Then("the Support Assistant offers only {string} models") do |provider_label|
  provider = LlmModels::PROVIDERS.values.find { |p| p[:label] == provider_label }
  expect(page).to have_select("#{sa_frame}-model-select", options: provider[:models].map(&:first))
end

When("Meera picks the model {string}") do |label|
  select label, from: "#{sa_frame}-model-select"
end

# X77 — the window's own fields, with a model the firm has no key for
When("Meera posts the question {string} with the model {string}") do |question, model|
  sa_open_window
  sa_post_from_page(support_agent_chats_path(sa_agent), sa_composer_fields.merge("message" => question, "llm_model" => model))
end

Then("the question was answered by {string}") do |model|
  expect(LlmService).to have_received(:ruby_llm_chat).with(hash_including(model:))
end

Then("the question was not answered by {string}") do |model|
  expect(LlmService).to have_received(:ruby_llm_chat).at_least(:once)
  expect(LlmService).not_to have_received(:ruby_llm_chat).with(hash_including(model:))
  expect(AgentChatMessage.where(role: "user").last.metadata.to_h).not_to have_key("model")
end

Then("the answer is named as by {string}") do |label|
  expect(page).to have_css("##{sa_frame} [data-role='model']", text: label, visible: :all)
end
