# Scenario Studio (FundScenario) - model-level steps, see features/fund/fund_scenarios.feature

def fund_scenario_params(str)
  str.split(";").to_h { |kv| kv.split("=", 2) }
end

def fund_scenario_company(index)
  ids = PortfolioInvestment.where(fund_id: @fund.id).distinct.order(:portfolio_company_id).pluck(:portfolio_company_id)
  ids[index.to_i - 1] || raise("No portfolio company #{index} in #{@fund.name}")
end

When('I create a fund scenario {string} as of the last portfolio investment date') do |name|
  date = PortfolioInvestment.where(fund_id: @fund.id).maximum(:investment_date)
  @fund_scenario = FundScenario.create!(fund: @fund, entity_id: @fund.entity_id, user: @user, name:, as_of_date: date)
  @touched_companies = []
end

Then('the fund scenario with no assumptions matches the fund\'s computed ratios') do
  date = @fund_scenario.as_of_date
  fpc = FundPortfolioCalcs.new(@fund, date)
  metrics = FundScenarioEngine.new(@fund_scenario, assumptions: []).fund_irr
  expect(metrics["irr"].to_f).to be_within(0.01).of(fpc.xirr.to_f)
  expect(metrics["moic"].to_f.round(2)).to eq(fpc.moic.first.to_f)
  expect(metrics["dpi"].to_f).to be_within(0.0001).of(fpc.dpi.to_f)
  expect(metrics["rvpi"].to_f).to be_within(0.0001).of(fpc.rvpi.to_f)
  expect(metrics["tvpi"].to_f).to be_within(0.0001).of(fpc.tvpi.to_f)
end

When('I add a fund scenario {string} assumption on portfolio company {int} with {string}') do |kind, index, params|
  company_id = fund_scenario_company(index)
  @touched_companies << company_id
  @fund_scenario.assumptions.create!(kind:, portfolio_company_id: company_id, effective_date: @fund_scenario.as_of_date, params: fund_scenario_params(params))
end

When('I add a fund scenario {string} assumption on portfolio company {int} in {int} months with {string}') do |kind, index, months, params|
  company_id = fund_scenario_company(index)
  @touched_companies << company_id
  @fund_scenario.assumptions.create!(kind:, portfolio_company_id: company_id, effective_date: @fund_scenario.as_of_date >> months, params: fund_scenario_params(params))
end

When('I add a fund scenario {string} assumption with {string}') do |kind, params|
  @fund_scenario.assumptions.create!(kind:, effective_date: @fund_scenario.as_of_date, params: fund_scenario_params(params))
end

Then('a fund scenario assumption dated before the as-of date is rejected') do
  a = @fund_scenario.assumptions.new(kind: "write_off", portfolio_company_id: fund_scenario_company(1), effective_date: @fund_scenario.as_of_date - 1)
  expect(a).not_to be_valid
  expect(a.errors[:effective_date].join).to include("on or after")
end

When('I run the fund scenario') do
  @fund_scenario.assumptions.reset
  @fund_scenario_result = @fund_scenario.request_run!(user_id: @user.id)
end

Then('the fund scenario result is ok') do
  @fund_scenario_result.reload
  expect(@fund_scenario_result.status).to eq("ok"), @fund_scenario_result.error_message
  expect(@fund_scenario_result.inputs_digest).to eq(@fund_scenario.inputs_digest)
end

Then('portfolio companies without assumptions keep their base IRR and MOIC') do
  untouched = @fund_scenario_result.base_companies.keys - @touched_companies.map(&:to_s)
  expect(untouched).not_to be_empty
  untouched.each do |id|
    expect(@fund_scenario_result.scenario_companies[id].slice("irr", "moic")).to eq(@fund_scenario_result.base_companies[id].slice("irr", "moic"))
  end
end

Then('the distribute step raises DPI and leaves TVPI unchanged') do
  steps = @fund_scenario_result.steps
  dist = steps.index { |s| s["kind"] == "distribute" }
  before = steps[dist - 1]["fund"]
  after = steps[dist]["fund"]
  expect(after["dpi"]).to be > before["dpi"]
  expect(after["tvpi"]).to be_within(0.0001).of(before["tvpi"])
end

When('I publish the fund scenario') do
  @published = FundScenarioPublisher.new(@fund_scenario).call
end

Then('the published ratios carry the scenario name and not {string}') do |label|
  expect(@published).not_to be_empty
  expect(@fund_scenario.fund_ratios.distinct.pluck(:scenario)).to eq([@fund_scenario.name])
  expect(@fund_scenario.fund_ratios.where(scenario: label)).to be_empty
  expect(@fund_scenario.reload.status).to eq("published")
end

Then('an investor cannot see the fund scenario or its published ratios') do
  investor_user = User.joins(:roles).where(roles: { name: "investor" }).where.not(entity_id: @fund.entity_id).first
  expect(investor_user).to be_present
  investor_user.update_column(:curr_role, "investor")
  expect(FundScenarioPolicy.new(investor_user, @fund_scenario).show?).to be(false)
  expect(FundScenarioPolicy::Scope.new(investor_user, FundScenario).resolve).to be_empty
  visible = FundRatioPolicy::Scope.new(investor_user, FundRatio).resolve.where(computation_context_type: "FundScenario")
  expect(visible).to be_empty
end
