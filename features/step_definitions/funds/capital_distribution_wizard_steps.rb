# Steps for features/funds/distributions/capital_distribution_wizard.feature
# Every other distribution scenario switches to Classic Form; these click through the steps.

When('I open the new Capital Distribution wizard for {string}') do |fund_name|
  visit(fund_path(Fund.find_by!(name: fund_name)))
  click_tab("Distributions") # under the fund page's Cash Flows dropdown
  click_on("New Distribution")
end

Then('the distribution wizard shows step {string}') do |header|
  expect(page).to have_css(".setup-content .card-header", text: header, visible: true, wait: 10)
end

When('I start the distribution wizard') do
  click_on("Let's get started")
end

When('I enter the distribution title {string} and date {string} and go to the next step') do |title, date|
  within("#step-2") do
    fill_in("capital_distribution_title", with: title)
    fill_in("capital_distribution_distribution_date", with: date)
    click_on("Next")
  end
end

When('I enter the distribution income {string} and go to the next step') do |income|
  within("#step-3") do
    fill_in("capital_distribution_income", with: income)
    click_on("Next")
  end
end

When('I save the distribution from the wizard') do
  within("#step-4") { click_on("Save") }
  expect(page).to have_content("Capital distribution was successfully created")
end

Then('the capital distribution {string} is saved with income {string}') do |title, income|
  @capital_distribution = CapitalDistribution.find_by!(title:)
  expect(@capital_distribution.income.to_d).to eq(income.to_d)
end

When("I open the distribution's edit wizard at the amounts step") do
  visit(edit_capital_distribution_path(@capital_distribution))
  click_on("Continue")
  within("#step-2") { click_on("Next") }
  step 'the distribution wizard shows step "3. Amounts & Unit Prices"'
end

Then('the distribution income field is read-only') do
  expect(page).to have_field("capital_distribution_income", disabled: true)
  expect(page).to have_content("can't be changed here")
end

# have_field finds the input through its label, so this fails if the label's for= doesn't match the id
Then('the unit price fields {string} have ids {string}') do |unit_types, ids|
  unit_types.split(", ").zip(ids.split(", ")).each do |unit_type, id|
    expect(page).to have_field("#{unit_type} Unit Price", id:)
  end
end
