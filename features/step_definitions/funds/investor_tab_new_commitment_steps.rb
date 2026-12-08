# Steps for features/funds/commitments/investor_tab_new_commitment.feature

Given('there is a stakeholder {string} for the entity') do |name|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Entity")
  @investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: name)
end

Given('the entity has commitment form types {string}') do |tags|
  tags.split(", ").each { |tag| FormType.create!(entity: @entity, name: "CapitalCommitment", tag:) }
end

When("I open the stakeholder's Commitments tab") do
  # The tab lazy-loads this list into its turbo frame
  visit capital_commitments_path(investor_id: @investor.id)
end

When("I open the fund's Commitments list") do
  @fund = Fund.find_by!(name: "Alpha Fund")
  visit capital_commitments_path(fund_id: @fund.id)
end

When('I click {string} on the Commitments tab') do |label|
  click_link(label)
end

# rack_test doesn't apply CSS, so the (Bootstrap-hidden) menu's links can be read and clicked as is
Then('the New Commitment menu lists the form types {string}') do |tags|
  menu = find("button", text: "New Commitment").sibling(".dropdown-menu")
  expect(menu.all("a.dropdown-item").map { |link| link.text.strip }).to eq(tags.split(", "))
end

When('I choose {string} from the New Commitment menu') do |tag|
  find("button", text: "New Commitment").sibling(".dropdown-menu").click_link(tag)
end

Then('the new commitment Fund select lists {string}') do |names|
  expect(page).to have_select("capital_commitment[fund_id]", options: names.split(", "))
end

Then('the new commitment form is of type {string}') do |tag|
  form_type = FormType.find_by!(entity: @entity, name: "CapitalCommitment", tag:)
  expect(URI.parse(current_url).query).to include("capital_commitment%5Bform_type_id%5D=#{form_type.id}")
end

When('I choose the fund {string} on the new commitment form') do |fund_name|
  # Controllers are lazy-loaded (controllers/index.js): a change before commitment-fund connects is missed
  connected = %(!!window.Stimulus?.controllers.some((controller) => controller.identifier === "commitment-fund"))
  Timeout.timeout(10) { sleep(0.1) until page.evaluate_script(connected) }
  select(fund_name, from: "capital_commitment[fund_id]")
end

Then('the new commitment form is for {string} with {string} selected') do |fund_name, investor_name|
  expect(page).to have_content("Capital Commitment : New for #{fund_name}")
  expect(page).to have_select("capital_commitment[fund_id]", selected: fund_name)
  expect(page).to have_select("capital_commitment[investor_id]", selected: investor_name, visible: :all)
end

Then('the new commitment form is for {string} with no stakeholder selected') do |fund_name|
  expect(page).to have_content("Capital Commitment : New for #{fund_name}")
  expect(page).to have_select("capital_commitment[fund_id]", selected: fund_name)
  expect(find_field("capital_commitment[investor_id]", visible: :all).value).to be_blank
end

# The fund-less form has no Save button: post it directly, as a stale or hand-made request would
When('a new commitment for the stakeholder is submitted without a fund') do
  page.driver.submit(:post, capital_commitments_path, { capital_commitment: { investor_id: @investor.id } })
end

Then('I am told to select a fund for the commitment') do
  expect(page).to have_content("Select a fund for the commitment.")
end
