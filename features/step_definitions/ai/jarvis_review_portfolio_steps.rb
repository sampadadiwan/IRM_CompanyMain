# frozen_string_literal: true

# Steps for the portfolio reviews (docs/modules/ai/jarvis/jarvis_reviews_design.md, "Portfolio review business rules", rules PORT-*).
# The writer is the fake chat of jarvis_review_steps.rb; the positions, valuations and KPIs are real rows read through the real tools.
module JarvisReviewPortfolioSteps
  def jrp_company(firm, name)
    Investor.find_by(entity_id: firm.id, investor_name: name) ||
      FactoryBot.create(:investor, entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: name),
                                   investor_name: name, category: "Portfolio Company")
  end

  def jrp_instrument(firm, company, name: "#{company.investor_name} Equity", category: "Unlisted", sector: "Tech", currency: "INR")
    InvestmentInstrument.find_by(entity_id: firm.id, portfolio_company_id: company.id, name:) ||
      FactoryBot.create(:investment_instrument, entity: firm, portfolio_company: company, name:, category:, sector:, currency:)
  end

  # One position, set the way the aggregate would have left it: held keeps units and a cost, exited sold them, written_off lost the cost
  def jrp_position(fund, company_name, row)
    firm = fund.entity
    company = jrp_company(firm, company_name)
    instrument = jrp_instrument(firm, company, sector: row["sector"].presence || "Tech", category: row["category"].presence || "Unlisted",
                                               currency: row["instrument currency"].presence || fund.currency)
    position = AggregatePortfolioInvestment.new(fund:, entity: firm, portfolio_company: company, investment_instrument: instrument)
    position.save!(validate: false)
    invested = row["invested"].to_i * 100
    held = row["status"] == "held"
    position.update_columns(quantity: held ? 100 : 0, bought_quantity: 100, sold_quantity: held ? 0 : 100, bought_amount_cents: invested,
                            sold_amount_cents: row["proceeds"].to_i * 100, cost_of_remaining_cents: held ? row["cost"].to_i * 100 : 0, cost_of_sold_cents: 0,
                            transfer_amount_cents: 0, transfer_quantity: 0, fmv_cents: held ? row["fmv"].to_i * 100 : 0,
                            unrealized_gain_cents: held ? (row["fmv"].to_i - row["cost"].to_i) * 100 : 0,
                            gain_cents: held ? 0 : (row["proceeds"].to_i - (invested / 100)) * 100, portfolio_income_cents: 0)
    position
  end

  def jrp_valuation(firm, company_name, per_share, days_ago)
    company = jrp_company(firm, company_name)
    instrument = jrp_instrument(firm, company)
    valuation = Valuation.new(entity: firm, owner: company, investment_instrument: instrument, valuation_date: days_ago.days.ago.to_date,
                              per_share_value_cents: per_share * 100, valuation_cents: per_share * 100 * 100, category: "Unlisted", sub_category: "Equity")
    valuation.save!(validate: false)
    valuation
  end

  def jrp_company_id(name) = Investor.find_by!(investor_name: name, category: "Portfolio Company").id
end

World(JarvisReviewPortfolioSteps)

Given("{string} has the fund {string} reporting in {word} with these positions:") do |firm, fund_name, currency, table|
  fund = jarvis_fund(fund_name, firm)
  fund.update_columns(currency: currency)
  table.hashes.each { |row| jrp_position(fund, row["company"], row) }
end

Given("{string} was valued at {int} per share {int} days ago by {string}") do |company, per_share, days, firm|
  jrp_valuation(jarvis_firm(firm), company, per_share, days)
end

# Reports and KPIs the way the KPI screen lists them: one report per date, its figures beneath
Given("{string} reported KPIs {int} days ago for {string}:") do |firm, days, company_name, table|
  entity = jarvis_firm(firm)
  company = jrp_company(entity, company_name)
  report = FactoryBot.build(:kpi_report, entity:, as_of: days.days.ago.to_date, user: jarvis_user_named("Meera"), portfolio_company: company)
  report.save!(validate: false)
  table.hashes.each do |row|
    mapping = InvestorKpiMapping.new(entity:, investor: company, reported_kpi_name: row["kpi"], standard_kpi_name: row["kpi"], data_type: row["type"],
                                     denomination: row["denomination"].presence, rag_direction: row["direction"].presence)
    mapping.save!(validate: false)
    kpi = FactoryBot.build(:kpi, entity:, kpi_report: report, name: row["kpi"], value: row["value"], display_value: row["value"], portfolio_company: company,
                                 investor_kpi_mapping: mapping)
    kpi.save!(validate: false)
    kpi.update_columns(percentage_change: row["change"].presence || 0, rag_status: row["rag"].presence)
  end
end

When("Meera asks Jarvis to review the portfolio of the fund {string}") do |name|
  jv_tool("start_review", { kind: "fund_portfolio", id: Fund.find_by!(name:).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the portfolio company {string}") do |name|
  jv_tool("start_review", { kind: "portfolio_company", id: jrp_company_id(name) })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the portfolio company {string} of another firm") do |name|
  jv_tool("start_review", { kind: "portfolio_company", id: Investor.find_by!(investor_name: name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the portfolio of the fund {string} of another firm") do |name|
  jv_tool("start_review", { kind: "fund_portfolio", id: Fund.find_by!(name:).id })
  @jr_told = @jarvis_json["for_model"]
end
