# frozen_string_literal: true

# Steps for features/ai/mcp_server/investor_people.feature. Records are made directly: the lookup only reads them.

# An investor of this firm with one contact, whose own company the contact signs in under
def people_lookup_contact(entity, investor_name, person, attrs = {})
  company = FactoryBot.create(:entity, entity_type: "Investor", name: investor_name)
  investor = FactoryBot.create(:investor, entity_id: entity.id, investor_entity_id: company.id, investor_name:, category: "LP")
  first, last = person.split(" ", 2)
  user = FactoryBot.create(:user, entity: company, first_name: first, last_name: last)
  InvestorAccess.create!({ entity:, investor:, user:, email: user.email, first_name: first, last_name: last, approved: true }.merge(attrs))
  investor
end

Given("the people lookup has the contact {string} at the committed investor {string}, with {string}") do |person, investor_name, attrs|
  fund = cfo_fund("Fund P")
  switches = parse_kv(attrs).transform_values { |value| value == "true" }.symbolize_keys
  investor = people_lookup_contact(@entity, investor_name, person, switches)
  FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor:)
  # The fund is shared with the investor, or nobody there could be sent anything about it
  AccessRight.create!(entity: @entity, owner: fund, access_to_investor_id: investor.id, notify: false)
end

Given("the people lookup's firm is in sandbox") do
  @entity.entity_setting.update_columns(sandbox: true)
end

Given("the people lookup has a call from {int} days ago marked as sent to {string}") do |days, investor_name|
  fund = cfo_fund("Fund P")
  commitment = CapitalCommitment.find_by!(fund:, investor: Investor.find_by!(entity: @entity, investor_name:))
  @people_call = FactoryBot.create(:capital_call, fund:, entity: @entity, call_date: Time.zone.today - days)
  # Written straight to the table: making it through the model would generate and send the notice
  CapitalRemittance.where(capital_call_id: @people_call.id).delete_all
  CapitalRemittance.insert!({ entity_id: @entity.id, fund_id: fund.id, capital_call_id: @people_call.id, investor_id: commitment.investor_id,
                              capital_commitment_id: commitment.id, folio_id: commitment.folio_id, notification_sent: true,
                              created_at: Time.current, updated_at: Time.current })
end

When("I ask the people lookup who was told about that call") do
  step %(I call the investor_people MCP tool with arguments '{"view": "notices", "capital_call_id": #{@people_call.id}}')
end

Given("the people lookup has another firm with the contact {string}") do |person|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Rival FM")
  people_lookup_contact(other, "Rival LP", person)
end

Then("the people lookup should say that only {string} is reached") do |investor_name|
  reached = @mcp_payload["rows"].select { |row| row["gets_email"] == "yes" }.pluck("investor")
  expect(reached).to eq([investor_name])
end
