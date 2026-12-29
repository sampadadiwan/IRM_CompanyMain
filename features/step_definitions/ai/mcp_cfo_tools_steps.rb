# frozen_string_literal: true

#
# Steps for features/ai/mcp_server/mcp_cfo_tools.feature: the CFO-review tools (positions, KPI units, uncalled,
# income, conversions, FX rates). The data is built directly (no UI) because every scenario is about what the tool
# returns for a given set of rows, and for whose rows it must not return.

# "quantity=0;bought_quantity=100;bought=500;sold=0;fmv=0;sector=Fintech" -> {"quantity"=>"0", ...}
def parse_kv(text)
  text.to_s.split(";").to_h { |pair| pair.split("=", 2).map(&:strip) }
end

def cfo_portfolio_company(entity, name)
  Investor.find_by(entity_id: entity.id, investor_name: name) ||
    Investor.create!(entity_id: entity.id, investor_name: name, primary_email: "#{name.parameterize}@example.com", category: "Portfolio Company")
end

def cfo_fund(name)
  @cfo_funds ||= {}
  @cfo_funds.fetch(name)
end

# Amounts in the steps are major units (rupees / dollars); the table stores cents.
def cfo_cents(value)
  (value.to_d * 100)
end

Given("the firm has the fund {string} in {word}") do |name, currency|
  @cfo_funds ||= {}
  @cfo_funds[name] = FactoryBot.create(:fund, entity: @entity, name: name, currency: currency)
end

# Another firm with its own fund and a holding, to prove its rows never reach this user
Given("another firm has the fund {string} holding {string} worth {int}") do |fund_name, company, fmv|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Other Firm", currency: "INR")
  fund = FactoryBot.create(:fund, entity: other, name: fund_name, currency: "INR")
  step %(the fund "#{fund_name}" in the entity "Other Firm" holds "#{company}" with "quantity=10;bought_quantity=10;bought=100;fmv=#{fmv}")
  @other_fund = fund
end

Given("the fund {string} holds {string} with {string}") do |fund_name, company, attrs|
  fund = cfo_fund(fund_name)
  hold_in_fund(fund, company, attrs)
end

Given("the fund {string} in the entity {string} holds {string} with {string}") do |fund_name, entity_name, company, attrs|
  fund = Fund.find_by!(name: fund_name, entity: Entity.find_by!(name: entity_name))
  hold_in_fund(fund, company, attrs)
end

def hold_in_fund(fund, company, attrs)
  a = parse_kv(attrs)
  entity = fund.entity
  investor = cfo_portfolio_company(entity, company)
  instrument = InvestmentInstrument.create!(entity: entity, portfolio_company: investor, name: a.fetch("instrument", "#{company} Equity"),
                                            category: a.fetch("category", "Unlisted"), sub_category: a.fetch("sub_category", "Equity"),
                                            sector: a.fetch("sector", "Software"), currency: a.fetch("instrument_currency", fund.currency))
  holding = AggregatePortfolioInvestment.new(
    entity: entity, fund: fund, portfolio_company: investor, investment_instrument: instrument, portfolio_company_name: company,
    quantity: a.fetch("quantity", 0), bought_quantity: a.fetch("bought_quantity", 0), sold_quantity: a.fetch("sold_quantity", 0),
    transfer_quantity: a.fetch("transfer_quantity", 0)
  )
  holding.assign_attributes(
    bought_amount_cents: cfo_cents(a.fetch("bought", 0)), sold_amount_cents: cfo_cents(a.fetch("sold", 0)),
    fmv_cents: cfo_cents(a.fetch("fmv", 0)), cost_of_remaining_cents: cfo_cents(a.fetch("cost_of_remaining", 0)),
    unrealized_gain_cents: cfo_cents(a.fetch("unrealized", 0)), gain_cents: cfo_cents(a.fetch("gain", 0)),
    transfer_amount_cents: -cfo_cents(a.fetch("transfer", 0)), portfolio_income_cents: cfo_cents(a.fetch("income", 0))
  )
  holding.save!
  @cfo_holdings ||= {}
  @cfo_holdings[[fund.name, company]] = holding
end

Given("the user can open only the fund {string}") do |fund_name|
  @user.remove_role(:company_admin)
  @user.add_role(:employee)
  AccessRight.create!(entity: @entity, owner: cfo_fund(fund_name), user_id: @user.id, notify: false, permissions: [:read])
end

When("I call the {word} MCP tool with arguments {string}") do |tool_name, json|
  # {{fund:Fund 1}} stands for that fund's id, which the scenario cannot know
  args = JSON.parse(json.gsub(/\{\{fund:([^}]+)\}\}/) { cfo_fund(Regexp.last_match(1)).id.to_s }).symbolize_keys
  response = mcp_tool_class(tool_name).call(server_context: { user: @user, entity: @entity }, **args)
  @mcp_payload = JSON.parse(response.content.first[:text])
end

Then("the MCP rows should name exactly {string}") do |names|
  rows = @mcp_payload.is_a?(Hash) ? @mcp_payload["rows"] : @mcp_payload
  expect(@mcp_payload).not_to be_a(Hash) if @mcp_payload.is_a?(Hash) && @mcp_payload["error"]
  actual = rows.pluck("portfolio_company").sort
  expect(actual).to eq(names.split(",").map(&:strip).sort)
end

Then("the MCP row for {string} should have {word} {string}") do |company, key, expected|
  rows = @mcp_payload.is_a?(Hash) ? @mcp_payload["rows"] : @mcp_payload
  row = rows.find { |r| r["portfolio_company"] == company }
  expect(row).to be_present, "no row for #{company} in #{rows.pluck('portfolio_company')}"
  expect(row[key].to_s).to eq(expected)
end

Then("the MCP payload should include {string}") do |fragment|
  expect(@mcp_payload.to_json).to include(fragment)
end

Then("the MCP payload should not include {string}") do |fragment|
  expect(@mcp_payload.to_json).not_to include(fragment)
end

Then("the MCP payload should be empty") do
  rows = @mcp_payload.is_a?(Hash) ? (@mcp_payload["rows"] || []) : @mcp_payload
  expect(rows).to be_empty
end

Then("the MCP payload should report separate totals for {string} and {string}") do |a, b|
  totals = @mcp_payload["totals_by_currency"]
  expect(totals).to be_present, "expected totals_by_currency, got #{@mcp_payload}"
  expect(totals.pluck("currency")).to contain_exactly(a, b)
end

Then("the MCP total for {string} should be {float}") do |currency, expected|
  totals = @mcp_payload["totals_by_currency"] || [@mcp_payload]
  row = totals.find { |t| t["currency"] == currency }
  expect(row).to be_present, "no total for #{currency} in #{@mcp_payload}"
  expect(row["total"]).to be_a(Numeric)
  expect(row["total"]).to eq(expected)
end

Then("the MCP groups should be {string}") do |expected|
  groups = @mcp_payload["groups"]
  expect(groups).to be_present, "expected groups, got #{@mcp_payload}"
  pairs = groups.map { |g| "#{g['group']}=#{g['total'].to_f.to_i}" }.sort
  expect(pairs).to eq(expected.split(",").map(&:strip).sort)
end

# ---- KPIs -------------------------------------------------------------------------------------------------

Given("{string} reports the KPI {string} as {string} with {string}") do |company, name, value, attrs|
  a = parse_kv(attrs)
  investor = cfo_portfolio_company(@entity, company)
  @cfo_reports ||= {}
  report = (@cfo_reports[[company, a.fetch("as_of", "2026-09-30")]] ||= KpiReport.new(entity: @entity, portfolio_company_id: investor.id, user: @user).tap do |r|
    r.as_of = Date.parse(a.fetch("as_of", "2026-09-30"))
    r.period = a.fetch("period", "quarter")
    r.tag_list = "Actual"
    r.save!
  end)
  mapping = InvestorKpiMapping.create!(entity: @entity, investor: investor, reported_kpi_name: name, standard_kpi_name: a.fetch("standard", name),
                                       category: "Income Statement", data_type: a.fetch("data_type", "money"),
                                       denomination: a["denomination"], fx_conversion_method: "not_applicable")
  # The step gives the figure in its denomination; it is stored as the full amount, as the upload stores it
  value = value.to_d * KpiUnit.scale(mapping)
  mapping.update_columns(rag_direction: a["rag_direction"], rag_red_threshold: a["red"], rag_green_threshold: a["green"]) if a["rag_direction"]
  kpi = Kpi.new(kpi_report: report, entity: @entity, portfolio_company_id: investor.id, name: name, value: value,
                display_value: a["display"], investor_kpi_mapping: mapping)
  kpi.save!
  kpi.update_columns(rag_status: a["rag"]) if a["rag"]
end

Given("{string} reports the KPI {string} as {string} with no mapping") do |company, name, value|
  investor = cfo_portfolio_company(@entity, company)
  report = KpiReport.new(entity: @entity, portfolio_company_id: investor.id, user: @user)
  report.as_of = Date.parse("2026-06-30")
  report.period = "quarter"
  report.tag_list = "Actual"
  report.save!
  kpi = Kpi.new(kpi_report: report, entity: @entity, portfolio_company_id: investor.id, name: name, value: value)
  # Rows from before mappings were required carry none; the tool must say the unit is unknown, not guess it
  kpi.created_at = Time.zone.local(2026, 1, 1)
  kpi.save!
end

# ---- commitments, income, conversions, rates ------------------------------------------------------------

Given("the fund {string} has an investor committed {int} and called {int}") do |fund_name, committed, called|
  fund = cfo_fund(fund_name)
  commitment = FactoryBot.create(:capital_commitment, fund: fund, entity: @entity)
  commitment.update_columns(committed_amount_cents: committed * 100, call_amount_cents: called * 100)
  fund.update_columns(committed_amount_cents: fund.committed_amount_cents + (committed * 100), call_amount_cents: fund.call_amount_cents + (called * 100))
end

Given("the fund {string} received a {string} cashflow of {int} from {string} on {string}") do |fund_name, tag, amount, company, date|
  fund = cfo_fund(fund_name)
  holding = @cfo_holdings.fetch([fund_name, company])
  PortfolioCashflow.create!(entity: fund.entity, fund: fund, portfolio_company: holding.portfolio_company, aggregate_portfolio_investment: holding,
                            investment_instrument: holding.investment_instrument, payment_date: Date.parse(date), amount_cents: amount * 100, tag: tag)
end

Given("the fund {string} converted {int} units of {string} into {int} units of equity on {string}") do |fund_name, from_qty, company, to_qty, date|
  fund = cfo_fund(fund_name)
  holding = @cfo_holdings.fetch([fund_name, company])
  pi = PortfolioInvestment.new(fund: fund, entity: fund.entity, aggregate_portfolio_investment: holding, portfolio_company: holding.portfolio_company, investment_instrument: holding.investment_instrument,
                               investment_date: Date.parse(date), quantity: from_qty, excused_folio_ids: [])
  pi.save!(validate: false)
  to_instrument = InvestmentInstrument.create!(entity: fund.entity, portfolio_company: holding.portfolio_company, name: "#{company} Equity (converted)",
                                               category: "Unlisted", sub_category: "Equity", sector: "Software", currency: fund.currency)
  sc = StockConversion.new(entity: fund.entity, fund: fund, from_portfolio_investment: pi, from_instrument: holding.investment_instrument,
                           from_quantity: from_qty, to_instrument: to_instrument, to_quantity: to_qty, conversion_date: Date.parse(date))
  sc.save!(validate: false)
end

Given("the firm has the exchange rate {word} to {word} of {float} as of {string}") do |from, to, rate, as_of|
  ExchangeRate.where(entity_id: @entity.id, from: from, to: to).delete_all
  ExchangeRate.create!(entity: @entity, from: from, to: to, rate: rate, as_of: Date.parse(as_of), source: "manual")
end

Given("another firm has the exchange rate {word} to {word} of {float}") do |from, to, rate|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Rate Firm", currency: "INR")
  ExchangeRate.create!(entity: other, from: from, to: to, rate: rate, as_of: Date.parse("2026-12-01"), source: "manual")
end

Given("the fund {string} has committed {int} and called {int}") do |fund_name, committed, called|
  cfo_fund(fund_name).update_columns(committed_amount_cents: committed * 100, call_amount_cents: called * 100)
end

Given("an older {word} to {word} rate of {float} as of {string}") do |from, to, rate, as_of|
  ExchangeRate.create!(entity: @entity, from: from, to: to, rate: rate, as_of: Date.parse(as_of), source: "manual")
end

Then("the MCP rows should number {int}") do |count|
  rows = @mcp_payload.is_a?(Hash) ? @mcp_payload["rows"] : @mcp_payload
  expect(rows.size).to eq(count), "got #{@mcp_payload.to_json[0, 400]}"
end

Then("the MCP cashflow total for {string} tagged {string} should be {float}") do |currency, tag, expected|
  row = @mcp_payload["totals"].find { |t| t["currency"] == currency && t["tag"] == tag }
  expect(row).to be_present, "no #{currency}/#{tag} total in #{@mcp_payload['totals']}"
  expect(row["total"]).to eq(expected)
end

Given("the company {string} has a valuation of {int} per share") do |company, per_share|
  holding = @cfo_holdings.values.find { |h| h.portfolio_company_name == company }
  valuation = Valuation.new(entity: holding.entity, owner: holding.portfolio_company, investment_instrument: holding.investment_instrument,
                            valuation_date: Date.parse("2026-12-01"), per_share_value_cents: per_share * 100, source: "manual")
  valuation.save!(validate: false)
end
