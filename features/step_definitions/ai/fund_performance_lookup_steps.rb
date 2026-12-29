# frozen_string_literal: true

# Steps for features/ai/mcp_server/fund_performance_lookup.feature. Ratios, workings and payments are inserted straight into their tables:
# making them through the app would run the ratio engine and send notices, and the lookup only reads them.

# One set of stored returns with the working a ratio run keeps beside them. Amounts are in rupees
def returns_store(fund, owner, date, irr, paid_in, given_back, held, commitment: nil)
  cents = { "Capital paid in" => paid_in, "Distributions" => given_back, "Portfolio value (FMV)" => held }.transform_values { |rupees| rupees * 100 }
  parts = { numerator: cents.slice("Distributions", "Portfolio value (FMV)").map { |part, amount| { part:, cents: amount } }, denominator: [{ part: "Capital paid in", cents: cents["Capital paid in"] }] }
  flows = [{ date: "2023-01-15", kind: "paid_in", cents: -paid_in * 100, count: 1 }, { date:, kind: "fmv", cents: held * 100, count: 1 }]
  base = { entity_id: fund.entity_id, fund_id: fund.id, capital_commitment_id: commitment&.id, owner_type: owner.class.name, owner_id: owner.id, end_date: date, scenario: "Default",
           latest: true, created_at: Time.current, updated_at: Time.current }
  { "XIRR" => [irr, { kind: "irr", flows: }], "TVPI" => [(given_back + held).to_d / paid_in, { kind: "multiple", parts: }] }.each do |name, (value, working)|
    FundRatio.insert!(base.merge(name:, value:, display_value: value.to_s))
    ratio = FundRatio.where(fund_id: fund.id, owner_type: owner.class.name, owner_id: owner.id, name:).order(:id).last
    FundRatioWorking.create!(fund_ratio: ratio, working: { v: 1, **working, formula_adjustments: [] })
  end
end

def returns_commitment(fund, investor_name)
  CapitalCommitment.find_by!(fund:, investor: Investor.find_by!(entity: @entity, investor_name:))
end

Given("the returns lookup's IRR service always answers {int} percent") do |percent|
  allow_any_instance_of(XirrApi).to receive(:xirr).and_return(percent / 100.0)
end

Given("the returns lookup has stored for {string} on {string} an IRR of {float} with {int} paid in, {int} given back and {int} held") do |fund_name, date, irr, paid_in, given_back, held|
  @returns_date = date
  fund = cfo_fund(fund_name)
  returns_store(fund, fund, date, irr, paid_in, given_back, held)
end

Given("the returns lookup has stored for the investor {string} of {string} an IRR of {float} with {int} paid in, {int} given back and {int} held") do |investor_name, fund_name, irr, paid_in, given_back, held|
  fund = cfo_fund(fund_name)
  investor = Investor.create!(entity_id: @entity.id, investor_name:, primary_email: "#{investor_name.parameterize}@example.com", category: "LP")
  commitment = FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor:)
  returns_store(fund, commitment, @returns_date, irr, paid_in, given_back, held, commitment:)
end

Given("the returns lookup's {string} has built up {int} of carry by {string}") do |fund_name, rupees, date|
  fund = cfo_fund(fund_name)
  FactoryBot.build(:account_entry, entity: @entity, fund:, capital_commitment: nil, investor: nil, folio_id: nil, name: "Estimated Carry", entry_type: "Carry",
                                   amount_cents: rupees * 100, folio_amount_cents: rupees * 100, reporting_date: date, cumulative: true).save!(validate: false)
end

Given("the returns lookup's {string} has a published what-if for {string} with a multiple of {float}") do |fund_name, date, multiple|
  fund = cfo_fund(fund_name)
  FundRatio.where(fund_id: fund.id).update_all(latest: false)
  FundRatio.insert!({ entity_id: @entity.id, fund_id: fund.id, owner_type: "Fund", owner_id: fund.id, name: "TVPI", value: multiple, display_value: "#{multiple} x", end_date: date,
                      scenario: "Exit at three times", latest: true, created_at: Time.current, updated_at: Time.current })
end

Given("the returns lookup has a payment of {int} to {string} of {string} on {string} not marked completed") do |rupees, investor_name, fund_name, date|
  fund = cfo_fund(fund_name)
  commitment = returns_commitment(fund, investor_name)
  times = { created_at: Time.current, updated_at: Time.current }
  CapitalDistribution.insert!({ entity_id: @entity.id, fund_id: fund.id, title: "Distribution 1", distribution_date: date, **times })
  CapitalDistributionPayment.insert!({ entity_id: @entity.id, fund_id: fund.id, capital_distribution_id: CapitalDistribution.where(fund_id: fund.id).maximum(:id), investor_id: commitment.investor_id,
                                       capital_commitment_id: commitment.id, investor_name:, folio_id: commitment.folio_id, payment_date: date, gross_payable_cents: rupees * 100, completed: false, **times })
end

When("I ask the returns lookup about the other firm's fund") do
  step %(I call the fund_performance MCP tool with arguments '{"fund_ids": [#{@other_fund.id}]}')
end

Then("the returns lookup should give {string} these figures:") do |fund_name, table|
  row = @mcp_payload.find { |found| found["fund"] == fund_name }
  expect(row).to be_present, "no row for #{fund_name} in #{@mcp_payload.to_json}"
  table.rows_hash.each { |key, expected| expect(row[key].to_s).to eq(expected), "#{key} is #{row[key]}, not #{expected}" }
end

Then("the returns lookup should rank {string}") do |names|
  expect(@mcp_payload.pluck("investor")).to eq(names.split(",").map(&:strip))
end

Then("the returns lookup should not be offered to an investor") do
  @user.curr_role = "investor"
  expect(FundPerformanceTool.accessible_by?(@user)).to be(false)
end

# A bridge note turned into shares, as the app stores it: the new shares keep the day the note was bought. The rows are inserted directly
Given("the returns lookup's {string} bought a note for {int} on {string} and turned it into shares on {string}") do |fund_name, rupees, bought_on, converted_on|
  fund = cfo_fund(fund_name)
  company = Investor.create!(entity_id: @entity.id, investor_name: "Clinic Co", primary_email: "clinic-co@example.com", category: "Portfolio Company")
  instrument = InvestmentInstrument.create!(entity: @entity, portfolio_company: company, name: "Clinic Co Note", category: "Unlisted", sub_category: "Equity", sector: "Health", currency: "INR")
  base = { entity_id: @entity.id, fund_id: fund.id, created_at: Time.current, updated_at: Time.current }
  @note, @shares = [nil, converted_on].map do |conversion_date|
    AggregatePortfolioInvestment.insert!({ **base, portfolio_company_id: company.id })
    holding = AggregatePortfolioInvestment.where(fund_id: fund.id).maximum(:id)
    PortfolioInvestment.insert!({ **base, portfolio_company_id: company.id, aggregate_portfolio_investment_id: holding, investment_date: bought_on, conversion_date:, quantity: 10,
                                          amount_cents: rupees * 100, excused_folio_ids: [] })
    { holding:, id: PortfolioInvestment.where(fund_id: fund.id).maximum(:id) }
  end
  StockConversion.insert!({ **base, from_portfolio_investment_id: @note[:id], to_portfolio_investment_id: @shares[:id], from_instrument_id: instrument.id, to_instrument_id: instrument.id, conversion_date: converted_on,
                                    from_quantity: 10, to_quantity: 10 })
end

# What each window says of the conversion. The holdings' values are given (at cost throughout), so nothing is ever a gain or a loss
Then("the returns lookup should count these purchases and conversions of {string}:") do |fund_name, table|
  fund = cfo_fund(fund_name)
  bought, converted = PortfolioInvestment.where(id: @shares[:id]).pick(:investment_date, :conversion_date)
  at = lambda do |date|
    on = Date.parse(date)
    values = { @note[:holding] => on >= bought && on < converted, @shares[:holding] => on >= converted }
    calc = double("calculator at #{date}")
    allow(calc).to receive(:holding_fmv_cents) { |api| values.fetch(api.id) ? PortfolioInvestment.where(id: @note[:id]).pick(:amount_cents) : 0 }
    RatioReview::RatioRebuild::Result.new(fund:, end_date: on, calc:)
  end
  table.hashes.each do |row|
    effects = RatioReview::ChangeEffects.new(at.call(row["from"]), at.call(row["to"]))
    holdings = effects.holdings.index_by { |holding| holding[:api].id }
    found = [effects.new_investments.sum(:amount_cents), holdings[@note[:holding]][:converted], holdings[@shares[:holding]][:converted]].map { |cents| (cents / 100).to_i }
    expect(found).to eq(row.values_at("new money", "out of the note", "into the shares").map(&:to_i)), "#{row['from']} to #{row['to']}: #{found}"
    expect(holdings.values.sum { |holding| holding[:revalued].abs }).to eq(0), "#{row['from']} to #{row['to']} shows a gain or loss"
  end
end

Then("the returns lookup should say why {string} is left out: {string}") do |fund_name, why|
  row = @mcp_payload.find { |found| found["fund"] == fund_name && found["investor"].nil? }
  expect(row).to be_present, "#{fund_name} is not named in #{@mcp_payload.to_json}"
  expect(row["note"]).to include(why)
end
