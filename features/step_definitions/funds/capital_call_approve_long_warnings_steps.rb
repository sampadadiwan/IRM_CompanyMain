When('I approve the capital call directly') do
  page.driver.submit :post, approve_capital_call_path(@capital_call), { force_save: "1" }
end

Given('the entity rewords {string} to {int} characters as a {string}') do |rule_name, length, severity|
  rule = ValidationRule.find_by!(name: rule_name, entity_id: nil, is_default: true)
  wording = "Notices are missing for %{remittances_without_notices}. "
  wording += "Generate every call notice before approving. " * (length / 45)
  override = ValidationRuleOverride.find_or_initialize_by(validation_rule: rule, entity: @entity)
  override.update!(enabled: true, severity_override: severity, message_override: wording.first(length))
end

Then('the page message starts with {string}') do |text|
  expect(find("#page_alerts .flash-alert-body").text.strip).to start_with(text)
end

Then('the page message is at most {int} characters') do |limit|
  expect(find("#page_alerts .flash-alert-body").text.strip.length).to be <= limit
end

Then('the page message is cut short') do
  expect(find("#page_alerts .flash-alert-body").text.strip).to end_with("...")
end

Then('the page message is not cut short') do
  expect(find("#page_alerts .flash-alert-body").text.strip).not_to end_with("...")
end

Then('the capital call should still be unapproved') do
  expect(@capital_call.reload.approved).to be(false)
end
