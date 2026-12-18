# Cross-company stock conversion (merger: Apple → Orchard).
# The holding moves to another portfolio company as a transfer of cost, never as a sell + buy.

def apple_company
  @entity.investors.portfolio_companies.find_by!(investor_name: "Apple")
end

def company_named(name)
  @entity.investors.portfolio_companies.find_by!(investor_name: name)
end

def build_cross_company_conversion(from_pi, quantity, confirm:)
  StockConversion.new(entity_id: @entity.id, fund: @fund, from_portfolio_investment: from_pi,
                      from_instrument: from_pi.investment_instrument, to_instrument: @merger_instrument,
                      from_quantity: quantity, to_quantity: quantity, conversion_date: Time.zone.today,
                      notes: "Merger", confirm_cross_company: confirm)
end

Given('Apple has merged into {string} with an instrument {string} valued at {string}') do |company, instrument, value|
  steps %(Given there is an existing portfolio company "name=#{company};primary_email=ir@#{company.downcase}.com;category=Portfolio Company")
  @merger_company = company_named(company)
  apple_currency = PortfolioInvestment.buys.where(portfolio_company_id: apple_company.id).first.investment_instrument.currency
  @merger_instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: @merger_company,
                                                                 name: instrument, currency: apple_currency, investment_domicile: "Domestic")
  next if value == "none"

  FactoryBot.create(:valuation, entity: @entity, owner: @merger_company, investment_instrument: @merger_instrument,
                                valuation_date: Time.zone.today, per_share_value_cents: value.to_d)
end

When('I convert every Apple holding into {string} with confirmation') do |_instrument|
  # The import has one buy and one sell in Apple; the merger must not add sells of its own
  @apple_sells_before = PortfolioInvestment.sells.where(portfolio_company_id: apple_company.id).count
  @conversions = PortfolioInvestment.buys.where(portfolio_company_id: apple_company.id, conversion_date: nil).map do |pi|
    sc = build_cross_company_conversion(pi, pi.net_quantity, confirm: "1")
    expect(StockConverter.call(stock_conversion: sc).success?).to be(true), sc.errors.full_messages.to_sentence
    sc
  end
  expect(@conversions).not_to be_empty
end

When('I convert {string} of one Apple holding into {string} with confirmation') do |quantity, _instrument|
  @stock_conversion = build_cross_company_conversion(PortfolioInvestment.buys.where(portfolio_company_id: apple_company.id).first, quantity.to_d, confirm: "1")
  @result = StockConverter.call(stock_conversion: @stock_conversion)
end

When('I convert {string} of one Apple holding into {string} without confirmation') do |quantity, _instrument|
  @stock_conversion = build_cross_company_conversion(PortfolioInvestment.buys.where(portfolio_company_id: apple_company.id).first, quantity.to_d, confirm: "0")
  @result = StockConverter.call(stock_conversion: @stock_conversion)
end

Then('the cross-company conversion must succeed') do
  expect(@result.success?).to be(true), @stock_conversion.errors.full_messages.to_sentence
  expect(@stock_conversion.reload.to_portfolio_investment.portfolio_company_id).to eq(@merger_company.id)
end

Then('the cross-company conversion must fail with {string}') do |message|
  expect(@result.success?).to be(false)
  expect(@stock_conversion.errors.full_messages.to_sentence).to include(message)
  expect(StockConversion.count).to eq(0)
end

Then('no holding must exist for {string}') do |company|
  expect(PortfolioInvestment.where(portfolio_company_id: company_named(company).id).count).to eq(0)
  # The Apple holdings are untouched
  PortfolioInvestment.where(portfolio_company_id: apple_company.id).find_each do |pi|
    expect(pi.transfer_quantity).to eq(0)
  end
end

Then('each converted holding must belong to {string} and keep its original investment date') do |company|
  @conversions.each do |sc|
    sc.reload
    to_pi = sc.to_portfolio_investment
    from_pi = sc.from_portfolio_investment
    expect(to_pi.portfolio_company_id).to eq(company_named(company).id)
    expect(to_pi.portfolio_company_name).to eq(company)
    expect(to_pi.investment_date).to eq(from_pi.investment_date)
    expect(to_pi.conversion_date).to eq(sc.conversion_date)
    expect(to_pi.investment_instrument_id).to eq(@merger_instrument.id)
    # Cost moves across unchanged: Orchard carries Apple's cost of the converted quantity
    expect(to_pi.ex_expenses_base_amount_cents).to eq(from_pi.base_cost_cents * sc.from_quantity)
    expect(sc.cross_company?).to be(true)
  end
end

Then('no cost valuation must be written for {string}') do |_instrument|
  # Only the valuation the merger setup created; the conversion must not add a "cost" price
  # at Apple's original investment date into Orchard's history.
  expect(Valuation.where(investment_instrument_id: @merger_instrument.id, source: "cost").count).to eq(0)
  expect(Valuation.where(investment_instrument_id: @merger_instrument.id).count).to eq(1)
end

Then('the Apple aggregate must hold nothing and the Orchard aggregate the converted quantity') do
  expect(AggregatePortfolioInvestment.where(portfolio_company_id: apple_company.id).sum(:quantity)).to eq(0)
  orchard_api = AggregatePortfolioInvestment.find_by!(portfolio_company_id: @merger_company.id)
  expect(orchard_api.quantity).to eq(@conversions.sum(&:to_quantity))
end

Then('the merger must not be recorded as a sale in Apple or a purchase in Orchard') do
  # The fund ledger and portfolio schedule treat only rows without a conversion_date as buys/sells.
  expect(PortfolioInvestment.sells.where(portfolio_company_id: apple_company.id).count).to eq(@apple_sells_before)
  expect(PortfolioInvestment.where(portfolio_company_id: @merger_company.id, conversion_date: nil).count).to eq(0)
end

Then('the portfolio company agent must not target {string}') do |company|
  expect(PortfolioCompanyAgent.new.targets(@entity.id).pluck(:id)).not_to include(company_named(company).id)
end

Then('the portfolio company agent must target {string}') do |company|
  expect(PortfolioCompanyAgent.new.targets(@entity.id).pluck(:id)).to include(company_named(company).id)
end

When('I reverse every stock conversion') do
  StockConversion.find_each do |sc|
    expect(StockConverterReverse.call(stock_conversion: sc).success?).to be(true), sc.errors.full_messages.to_sentence
  end
  expect(StockConversion.count).to eq(0)
end

Then('the Orchard aggregate must hold nothing') do
  expect(PortfolioInvestment.where(portfolio_company_id: @merger_company.id).count).to eq(0)
  expect(AggregatePortfolioInvestment.where(portfolio_company_id: @merger_company.id).sum(:quantity)).to eq(0)
end

# ---- Browser ----

When('I open the stock conversion form for one Apple holding') do
  @from_pi = PortfolioInvestment.buys.where(portfolio_company_id: apple_company.id).first
  visit(new_stock_conversion_path(stock_conversion: { from_portfolio_investment_id: @from_pi.id }))
  expect(page).to have_select("stock_conversion_to_portfolio_company_id", selected: "Apple")
end

Then('the cross-company warning must be hidden') do
  expect(page).to have_no_css("#cross_company_warning", visible: true)
end

When('I choose {string} as the to portfolio company') do |company|
  select(company, from: "stock_conversion_to_portfolio_company_id")
end

Then('the cross-company warning must be shown for {string}') do |company|
  expect(page).to have_css("#cross_company_warning", visible: true, text: "transfers the holding from Apple to #{company}")
end

Then('the to instrument list must offer only {string}') do |instrument|
  expect(page).to have_select("stock_conversion_to_instrument_id", options: [instrument])
end

When('I fill the conversion with {string} to {string} and save') do |from_qty, to_qty|
  fill_in("stock_conversion_from_quantity", with: from_qty)
  fill_in("stock_conversion_to_quantity", with: to_qty)
  click_on("Save")
end

Then('the transfer popup must explain the impact of moving {string} Apple into {string} {string} of {string}') do |from_qty, to_qty, instrument, company|
  within("#crossCompanyModal") do
    expect(page).to have_content("Immediate Actions")
    expect(page).to have_content("#{from_qty} Stock of Apple become #{to_qty} #{instrument} of #{company}")
    expect(page).to have_content("transfer, not a sale and a purchase")
    expect(page).to have_content("keeps the original date (#{I18n.l(@from_pi.investment_date)}) and cost")
    expect(page).to have_content("Valued from #{company}'s own valuations")
    expect(page).to have_content("Apple is left as it is")
    expect(page).to have_content("stops sending it KPI, document and valuation reminders")
    expect(page).to have_content("Can be reversed until the new holding is sold or converted")
    expect(page).to have_content("Conversion date: #{I18n.l(Time.zone.today)}")
  end
end

When('I cancel the transfer popup') do
  within("#crossCompanyModal") { click_on("Cancel") }
  expect(page).to have_no_css("#crossCompanyModal", visible: true)
end

Then('no stock conversion must have been created') do
  expect(StockConversion.count).to eq(0)
end

When('I click {string} in the transfer popup') do |label|
  within("#crossCompanyModal") { click_on(label) }
end
