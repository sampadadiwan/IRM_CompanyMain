# frozen_string_literal: true

# Steps for the portfolio reviews (docs/modules/ai/jarvis/jarvis_reviews_design.md, "Portfolio review business rules", rules PORT-*).
# The writer is the fake chat of jarvis_review_steps.rb; the positions, valuations and KPIs are real rows read through the real tools.
module JarvisReviewPortfolioSteps
  # Methods a scenario replaced, put back by the After hook
  def self.originals = (@originals ||= {})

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
    name = row["instrument"].presence || "#{company_name} Equity"
    instrument = jrp_instrument(firm, company, name:, sector: row["sector"].presence || "Tech", category: row["category"].presence || "Unlisted",
                                               currency: row["instrument currency"].presence || fund.currency)
    instrument.update_columns(sector: nil) if row["sector"] == "none"
    position = AggregatePortfolioInvestment.new(fund:, entity: firm, portfolio_company: company, investment_instrument: instrument)
    position.save!(validate: false)
    invested = row["invested"].to_i * 100
    held = row["status"] == "held"
    position.update_columns(quantity: held ? 100 : 0, bought_quantity: 100, sold_quantity: held ? 0 : 100, bought_amount_cents: invested,
                            sold_amount_cents: row["proceeds"].to_i * 100, cost_of_remaining_cents: held ? row["cost"].to_i * 100 : 0, cost_of_sold_cents: 0,
                            transfer_amount_cents: 0, transfer_quantity: 0, fmv_cents: held ? row["fmv"].to_i * 100 : 0,
                            unrealized_gain_cents: held ? (row["fmv"].to_i - row["cost"].to_i) * 100 : 0,
                            gain_cents: held ? 0 : (row["proceeds"].to_i - (invested / 100)) * 100, portfolio_income_cents: 0)
    (@jrp_figures ||= {})[position.id] = position.reload.attributes.slice("fmv_cents", "unrealized_gain_cents", "cost_of_remaining_cents", "bought_amount_cents", "gain_cents")
    jrp_purchase(fund, company, instrument, position) if held
    jrp_restore_figures
    position
  end

  # The purchase behind a held position, with no valuation yet: "was valued" links it to the valuation that prices it (valuation_id),
  # the way PortfolioInvestment#compute_buy_metrics records it
  def jrp_purchase(fund, company, instrument, position)
    purchase = PortfolioInvestment.new(fund:, entity: fund.entity, portfolio_company: company, investment_instrument: instrument, aggregate_portfolio_investment: position, excused_folio_ids: [],
                                       investment_date: 1.year.ago.to_date, quantity: 100, sub_category: "Equity", category: "Unlisted",
                                       ex_expenses_base_amount_cents: 100_000, amount_cents: 100_000, net_amount_cents: 100_000, notes: "review test")
    purchase.save!(validate: false)
    purchase.update_columns(net_quantity: 100, valuation_id: nil)
    purchase
  end

  def jrp_valuation(firm, company_name, per_share, days_ago, instrument_name: nil, source: "manual")
    company = jrp_company(firm, company_name)
    instrument = jrp_instrument(firm, company, name: instrument_name || "#{company.investor_name} Equity")
    valuation = Valuation.new(entity: firm, owner: company, investment_instrument: instrument, valuation_date: days_ago.days.ago.to_date,
                              per_share_value_cents: per_share * 100, valuation_cents: per_share * 100 * 100, category: "Unlisted", sub_category: "Equity", source:)
    valuation.save!(validate: false)
    jrp_price_holdings(company, instrument)
    jrp_restore_figures
    valuation
  end

  # A holding is priced by its instrument's newest manual or market mark; a "cost" row (recorded by a purchase) is not a revaluation
  def jrp_price_holdings(company, instrument)
    priced_by = Valuation.where(owner: company, investment_instrument: instrument).where.not(source: "cost").order(:valuation_date).last
    PortfolioInvestment.where(portfolio_company_id: company.id, investment_instrument_id: instrument.id).update_all(valuation_id: priced_by&.id)
  end

  # Saving a valuation re-prices the aggregate from the units and the per-share value; the scenario's table states the figures it wants
  def jrp_restore_figures
    (@jrp_figures || {}).each { |id, figures| AggregatePortfolioInvestment.where(id:).update_all(figures) }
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

Given("{string} instrument {string} of {string} was valued at {int} per share {int} days ago from source {word}") do |firm, instrument, company, per_share, days, source|
  jrp_valuation(jarvis_firm(firm), company, per_share, days, instrument_name: instrument, source:)
end

Given("the fund {string} is a {string} fund committed to {int}") do |name, category, committed|
  Fund.find_by!(name:).update_columns(category:, committed_amount_cents: committed * 100)
end

Given("the fund {string} is a feeder of the fund {string}") do |name, master|
  Fund.find_by!(name:).update_columns(master_fund_id: Fund.find_by!(name: master).id)
end

Given("Meera's KPI access is off") do
  meera = jarvis_user_named("Meera")
  meera.permissions.unset(:enable_kpis)
  meera.save!(validate: false)
end

# A failed read, not an empty one: the purchases tool answers with an error until the scenario ends
Given("the purchases behind the holdings cannot be read") do
  JarvisReviewPortfolioSteps.originals[:purchases] = PortfolioAssistantDataManager.instance_method(:list_portfolio_investments)
  PortfolioAssistantDataManager.send(:define_method, :list_portfolio_investments) { |*, **| { error: "unavailable" } }
end

After do
  if (original = JarvisReviewPortfolioSteps.originals.delete(:purchases))
    PortfolioAssistantDataManager.send(:define_method, :list_portfolio_investments, original)
  end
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
    # Stored as the upload stores it: the full amount, with a copy in display_value
    scale = KpiUnit.scale(mapping)
    amount = scale == 1 ? row["value"] : row["value"].to_d * scale
    kpi = FactoryBot.build(:kpi, entity:, kpi_report: report, name: row["kpi"], value: amount, display_value: amount.to_s, portfolio_company: company,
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
