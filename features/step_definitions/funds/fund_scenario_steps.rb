# Scenario Studio (FundScenario) - model-level steps, see features/funds/fund_scenarios.feature

def fund_scenario_params(str)
  str.split(";").to_h { |kv| kv.split("=", 2) }
end

def fund_scenario_company(index)
  ids = PortfolioInvestment.where(fund_id: @fund.id).distinct.order(:portfolio_company_id).pluck(:portfolio_company_id)
  ids[index.to_i - 1] || raise("No portfolio company #{index} in #{@fund.name}")
end

# collected_cents counts verified remittances paid on or before the as-of date; date them inside the window
Given('the fund\'s remittances are paid and verified on its first investment date') do
  date = PortfolioInvestment.where(fund_id: @fund.id).minimum(:investment_date)
  @fund.capital_remittances.find_each do |cr|
    cr.update_columns(collected_amount_cents: cr.call_amount_cents, folio_collected_amount_cents: cr.folio_call_amount_cents, verified: true, payment_date: date)
  end
  expect(@fund.capital_remittances.verified.where.not(collected_amount_cents: 0)).to exist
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

Then('the result stores compact cash flows that reproduce its fund IRR') do
  stored = @fund_scenario_result.flows
  expect(stored.dig("fund", "scenario")).to be_present
  expect(stored["companies"].keys).to match_array(@fund_scenario_result.base_companies.keys)
  # Combined rows never outnumber the flows they stand for
  rows = stored.dig("fund", "scenario")
  expect(rows.size).to be <= rows.sum { |r| r["n"] }
  xirr = FundScenarioXirr.new("cucumber")
  # Fund IRR is undefined when the fixture has no capital-call payments; then both must be undefined
  fund_irr = @fund_scenario_result.scenario_fund["irr"]
  replayed = xirr.call(FundScenarioFlows.load(rows), "fund")
  fund_irr.nil? ? expect(replayed).to(be_nil) : expect(replayed).to(be_within(0.01).of(fund_irr))

  # A company with a defined IRR: its stored flows give the same IRR
  id, metrics = @fund_scenario_result.scenario_companies.find { |_, m| m["irr"] && m["irr"] > -100 }
  expect(id).to be_present
  company_irr = xirr.call(FundScenarioFlows.load(stored.dig("companies", id, "scenario")), "company")
  expect(company_irr).to be_within(0.01).of(metrics["irr"])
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

When('I download the fund scenario PDF from its page') do
  # A second scenario of the same fund, which the PDF must not mention
  FundScenario.create!(fund: @fund, entity_id: @fund.entity_id, user: @user, name: "Another scenario", as_of_date: @fund_scenario.as_of_date)
  visit fund_scenario_path(@fund_scenario)
  path = Rails.root.join("tmp/fund_scenario_#{ENV.fetch('TEST_ENV_NUMBER', '')}_#{SecureRandom.hex(4)}.pdf")
  page.driver.with_playwright_page do |pw|
    download = pw.expect_download { pw.locator("#fund_scenario_pdf_btn").click }
    download.save_as(path.to_s)
  end
  @fund_scenario_pdf = PDF::Reader.new(path.to_s).pages.map(&:text).join("\n").squish
ensure
  FileUtils.rm_f(path) if path
end

Then('the fund scenario PDF has every section of this scenario only') do
  ["Studio check", "Result", "Assumptions", "What moves the fund", "Portfolio companies", "Cash flows", "Basis of figures"].each do |text|
    expect(@fund_scenario_pdf).to include(text)
  end
  @fund_scenario.assumptions.reload.each { |a| expect(@fund_scenario_pdf).to include(a.target_label.split.first) }
  expect(@fund_scenario_pdf).not_to include("Another scenario")
end

Then('an investor cannot see the fund scenario or its published ratios') do
  # An investor in this fund with real access: approved investor access, a read right on the fund,
  # and fund ratios switched on for investors - so the only thing hiding these rows is the scenario rule
  investor = @fund.capital_commitments.first.investor
  investor_user = FactoryBot.create(:user, entity: investor.investor_entity)
  investor_user.add_role(:investor)
  investor_user.update_column(:curr_role, "investor")
  InvestorAccess.create!(user: investor_user, investor:, entity: investor.entity, approved: true,
                         email: investor_user.email, first_name: "LP", last_name: "User")
  # The commitments import usually grants this already
  unless AccessRight.exists?(owner: @fund, access_to_investor_id: investor.id)
    access_right = AccessRight.new(owner: @fund, entity: @fund.entity, access_to_investor_id: investor.id)
    access_right.permissions.set(:read)
    access_right.save!
  end
  @fund.update!(show_fund_ratios: true)

  # Control: an ordinary fund ratio is visible to this investor
  reported = FundRatio.create!(owner: @fund, fund: @fund, entity: @fund.entity, name: "TVPI", value: 1.5, display_value: "1.5 x", end_date: @fund_scenario.as_of_date)
  visible = FundRatioPolicy::Scope.new(investor_user, FundRatio).resolve
  expect(visible.where(id: reported.id)).to exist

  # The scenario and its ratios are not
  expect(FundScenarioPolicy.new(investor_user, @fund_scenario).show?).to be(false)
  expect(FundScenarioPolicy::Scope.new(investor_user, FundScenario).resolve).to be_empty
  expect(visible.where(computation_context_type: "FundScenario")).to be_empty
  expect(FundRatioPolicy.new(investor_user, @fund_scenario.fund_ratios.first).show?).to be(false)
end
