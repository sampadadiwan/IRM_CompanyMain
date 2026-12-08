# frozen_string_literal: true

When("the assistant's answer is formatted for WhatsApp:") do |answer|
  @whatsapp_message = WhatsappResponseFormatter.format(answer)
end

Then("the WhatsApp message should be:") do |expected|
  expect(@whatsapp_message).to eq(expected)
end
