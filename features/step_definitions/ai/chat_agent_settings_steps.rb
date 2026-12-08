# Chat-only support agents — features/ai/support_agents/chat_agent_settings.feature (CHAT-E1, CHAT-E2)

Given("the support agent's chat is switched on") do
  @support_agent.update!(json_fields: (@support_agent.json_fields || {}).merge("chat_config" => { "enabled" => true }))
end

When('I untick {string} on the support agent\'s Edit page and save') do |label|
  visit edit_support_agent_path(@support_agent)
  # The real checkbox, found by its label, as an admin would untick it
  uncheck label
  click_on "Save"
  expect(page).to have_no_current_path(edit_support_agent_path(@support_agent))
end

Then("the support agent's chat is switched off") do
  expect(@support_agent.reload.chat_enabled?).to be(false)
end
