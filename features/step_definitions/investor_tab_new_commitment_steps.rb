# Steps for features/fund/investor_tab_new_commitment.feature

Given('there is a stakeholder {string} for the entity') do |name|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Entity")
  @investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: name)
end

When("I open the stakeholder's Commitments tab") do
  # The tab lazy-loads this list into its turbo frame
  visit capital_commitments_path(investor_id: @investor.id)
end

When("I open the fund's Commitments list") do
  visit capital_commitments_path(fund_id: @fund.id)
end

Then('the New Commitment menu lists the funds {string}') do |names|
  within(".dropdown-menu", text: "Commitment in fund") do
    expect(all("a.dropdown-item").map { |link| link.text.strip }).to eq(names.split(", "))
  end
end

When('I choose {string} from the New Commitment menu') do |fund_name|
  within(".dropdown-menu", text: "Commitment in fund") { click_link(fund_name) }
end

Then('the new commitment form is for {string} with {string} selected') do |fund_name, investor_name|
  fund = Fund.find_by!(name: fund_name)
  expect(page).to have_content("Capital Commitment : New for #{fund_name}")
  expect(find("#capital_commitment_fund_id", visible: :all).value).to eq(fund.id.to_s)
  expect(page).to have_select("capital_commitment[investor_id]", selected: investor_name)
end

Then('I should not see the New Commitment fund menu') do
  expect(page).to have_no_content("Commitment in fund")
end
