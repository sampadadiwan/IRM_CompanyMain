# frozen_string_literal: true

# S-5 (L2) — what the escalation mailed to CapHive support says. Read from the saved escalation, the text the mailer
# and the support screens show.
Then("the escalation summary shows {string}") do |text|
  expect(CustomerSupportEscalation.order(:id).last.summary).to include(text)
end

Then("the escalation summary does not show {string}") do |text|
  expect(CustomerSupportEscalation.order(:id).last.summary).not_to include(text)
end
