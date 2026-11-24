module PortfolioIncomeColumnSteps
  def pic_holding(company)
    AggregatePortfolioInvestment.find_by!(fund: @fund, portfolio_company_name: company)
  end

  def pic_amount(text) = text.delete(",").to_d

  def pic_add_cashflow(api, amount, tag)
    PortfolioCashflow.create!(entity: @entity, fund: api.fund, portfolio_company: api.portfolio_company,
                              investment_instrument: api.investment_instrument, aggregate_portfolio_investment: api,
                              payment_date: Time.zone.today, amount: pic_amount(amount), tag:)
  end

  def pic_column_index(label)
    index = gcs_headings("aggregate_portfolio_investments").index(label)
    raise Capybara::ExpectationNotMet, "No #{label} column" unless index

    index
  end

  def pic_row(company)
    find("table#aggregate_portfolio_investments tbody tr", text: company, match: :first, wait: 20)
  end

  def pic_row_companies
    all("table#aggregate_portfolio_investments tbody tr", visible: :all).map { |tr| tr.all("td", visible: :all).first&.text(:all)&.squish }
  end

  def pic_offered_labels
    gcs_editor.all("#grid_columns_add optgroup option", visible: :all).map { |o| "#{o.find(:xpath, '..', visible: :all)[:label]}.#{o.text(:all).strip}" }
  end
end
World(PortfolioIncomeColumnSteps)

Given("the fund has holdings {string}") do |list|
  gcs_keys(list).each do |holding|
    company, instrument_name = holding.split("/").map(&:strip)
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: company)
    investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: company, category: "Portfolio Company")
    instrument = FactoryBot.build(:investment_instrument, entity: @entity, portfolio_company: investor)
    key_values(instrument, "name=#{instrument_name};category=Unlisted;sub_category=Equity;sector=Tech")
    instrument.save!
    pi = FactoryBot.build(:portfolio_investment, entity: @entity, fund: @fund, investment_instrument: instrument,
                                                 portfolio_company: investor, quantity: 100, ex_expenses_base_amount_cents: 100_000_000)
    expect(PortfolioInvestmentCreate.call(portfolio_investment: pi)).to be_success
  end
end

Given("the holding {string} has Actual cashflows {string}") do |company, amounts|
  api = pic_holding(company)
  amounts.split("|").each { |amount| pic_add_cashflow(api, amount.strip, "") }
end

Given("the holding {string} has a {string} cashflow of {string}") do |company, tag, amount|
  pic_add_cashflow(pic_holding(company), amount, tag)
end

Given("my firm has a {string} form type") do |model_name|
  gcs_find_or_create_form_type(model_name)
end

When("I open the holdings table of the fund") do
  visit aggregate_portfolio_investments_path(fund_id: @fund.id, grid_only: true)
end

When("I sort the holdings table by {string} {string}") do |key, direction|
  visit aggregate_portfolio_investments_path(fund_id: @fund.id, grid_only: true, q: { s: "#{key} #{direction}" })
end

Then("the holding {string} should show {string} under {string}") do |company, value, label|
  gcs_eventually { gcs_headings("aggregate_portfolio_investments").include?(label) }
  index = pic_column_index(label)
  gcs_eventually { pic_row(company).all("td", visible: :all)[index]&.text(:all).to_s.squish == value }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "#{company} #{label} was #{pic_row(company).all('td', visible: :all)[index]&.text(:all).inspect}"
end

Then("the {string} heading should explain {string}") do |label, help|
  th = all("table#aggregate_portfolio_investments thead th", visible: :all).find { |h| gcs_heading_text(h) == label }
  expect(th).to be_present
  expect(th).to have_css("i.ti-info-circle[aria-label='#{help}']", visible: :all)
end

Then("the holdings table rows should be in the order {string}") do |companies|
  gcs_eventually { pic_row_companies == gcs_keys(companies) }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "rows were #{pic_row_companies.inspect}"
end

Then("{string} should be offered under {string}") do |label, group|
  gcs_eventually { pic_offered_labels.include?("#{group}.#{label}") }
end

Then("{string} should not be offered under {string}") do |label, group|
  expect(page).to have_css("#grid_columns_add", visible: :all, wait: 20)
  expect(pic_offered_labels).not_to include("#{group}.#{label}")
end
