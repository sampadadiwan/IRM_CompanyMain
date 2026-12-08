# frozen_string_literal: true

# Funds, replay and the message sent (openspec/changes/webhook-out-v2/business-rules.md). Reused: integrations_webhook_steps.rb
# (endpoints, stubs, requests), integrations_events_steps.rb (the call, Activity), integrations_teams_steps.rb.

Given("Alpha also has the fund {string}") do |name|
  Fund.create!(entity: integration_entity, name:, currency: "INR", unit_types: "A", category: "Category II", start_date: 1.year.ago.to_date,
               first_close_date: 1.year.ago.to_date, details: "Second fund")
end

When("I limit {string} to the funds {string}") do |name, funds|
  visit events_integration_connection_path(connection_named(name))
  choose "integration_funds_chosen"
  funds.split(",").map(&:strip).compact_blank.each { |fund| select fund, from: "integration_fund_ids" }
  click_button "integration_events_save"
end

When("the call is approved again") do
  event_call.update_columns(approved: false)
  step "Raj approves the call"
end

Then("{string} sends for every fund") do |name|
  expect(connection_named(name).reload.fund_ids).to eq([])
end

When("I post a fund limit of {string} to Beta's fund directly") do |name|
  page.driver.submit :patch, integration_connection_path(connection_named(name)),
                     { integration_connection: { subscribed_events: ["capital_call.approved"], fund_scope: "chosen", fund_ids: [@zeta_fund.id] } }
end

When("I replay the events of {string} from today to today") do |name|
  page.driver.submit :post, replay_integration_connection_path(connection_named(name)), { from: Time.zone.today.iso8601, to: Time.zone.today.iso8601 }
end

When("I replay the events of {string} from {string} to {string}") do |name, from, to|
  page.driver.submit :post, replay_integration_connection_path(connection_named(name)), { from:, to: }
end

Then("both requests carried the same delivery id and the second has X-CapHive-Replay {string}") do |value|
  first, second = webhook_requests.last(2)
  expect(header_of(second, "X-CapHive-Delivery")).to eq(header_of(first, "X-CapHive-Delivery"))
  expect(header_of(first, "X-CapHive-Replay")).to be_nil
  expect(header_of(second, "X-CapHive-Replay")).to eq(value)
  expect(JSON.parse(second[:body])["data"].keys).not_to include("replay", "retry_of")
end

Then("the Activity of {string} shows a {string} entry {string}") do |name, badge, result|
  visit activity_integration_connection_path(connection_named(name))
  row = all("#integration_activity tbody tr").find { |tr| tr.has_css?(".badge", text: badge) }
  expect(row).to be_present
  expect(row).to have_text(result)
end

When("I open the Activity of {string}") do |name|
  visit activity_integration_connection_path(connection_named(name))
end

Then("the entry's Message shows {string} and {string}") do |first, second|
  text = find("[id^='integration_message_'] pre", match: :first, visible: :all).text(:all)
  expect(text).to include(first.delete("\\")).and include(second)
end

Then("the Activity page doesn't show the signing secret") do
  expect(page.html).not_to include(@webhook_secrets.first)
  expect(page.html).not_to include("v1=")
end

Then("the Events tab of {string} offers the funds {string}") do |name, funds|
  visit events_integration_connection_path(connection_named(name))
  expect(all("#integration_fund_ids option").map(&:text)).to eq(funds.split(",").map(&:strip))
end

When("I post a replay of {string} for today directly") do |name|
  rack_browser.post replay_integration_connection_path(connection_named(name)), from: Time.zone.today.iso8601, to: Time.zone.today.iso8601
end
