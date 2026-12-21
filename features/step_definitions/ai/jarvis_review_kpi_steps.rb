# frozen_string_literal: true

# Steps for the KPI comparison review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.6, "KPI business rules"). The writer is the review
# feature's fake (jarvis_review_steps.rb); the KPI figures are real KpiReports and Kpis that the pack reads through list_portfolio_kpis.
module JarvisReviewKpiSteps
  PERIOD_NAMES = { "monthly" => "Month", "quarterly" => "Quarter", "yearly" => "Year" }.freeze

  def jrk_company(firm_name, name)
    firm = jarvis_firm(firm_name)
    Investor.find_by(entity_id: firm.id, investor_name: name) ||
      FactoryBot.create(:investor, entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: "#{name} Pvt"), investor_name: name,
                                   category: "Portfolio Company")
  end

  # One company's figures of one standard KPI, as its own mapping and reports would hold them.
  # reported: the company's own name for it ("Net sales"); the review matches on the standard name only
  # The table gives figures as a company's sheet does (crores, percent); they are stored as the upload stores them (full amount, fraction)
  def jrk_figures(firm_name, company_name, standard, table, reported: nil, period: "quarterly", data_type: "money", denomination: "crores", currency: "INR", rag: nil,
                  status: "approved", source: nil)
    firm = jarvis_firm(firm_name)
    company = jrk_company(firm_name, company_name)
    company.update_columns(json_fields: (company.json_fields || {}).merge("kpi_currency" => currency)) if currency
    mapping = InvestorKpiMapping.create!(entity: firm, investor: company, reported_kpi_name: reported || standard, standard_kpi_name: standard,
                                         data_type: data_type, denomination: (denomination if data_type == "money"), **(rag || {}))
    scale = KpiUnit.scale(mapping)
    # A threshold on the figure itself (no comparator) is a full amount too
    mapping.update!(rag_red_threshold: rag[:rag_red_threshold] * scale, rag_green_threshold: rag[:rag_green_threshold] * scale) if rag && rag[:rag_comparator_tag].nil?
    user = jarvis_user_named("Meera")
    table.hashes.each do |row|
      { "Actual" => row["actual"], "Budget" => row["budget"] }.each do |tag, value|
        next if value.blank?

        report = KpiReport.find_or_create_by!(entity: firm, portfolio_company_id: company.id, period: PERIOD_NAMES.fetch(period), as_of: Date.iso8601(row["as of"]),
                                              tag_list: tag) { |r| r.user = user }
        kpi = FactoryBot.create(:kpi, kpi_report: report, entity: firm, portfolio_company_id: company.id, name: reported || standard, value: value.to_d * scale,
                                      investor_kpi_mapping: mapping, status: status, source: source)
        # The status is worked out after save; make sure it has been, so a RAG scenario never depends on callback order
        kpi.reload.recompute_rag_status! if rag.present?
      end
    end
  end

  def jrk_review_facts = jr_review["facts"]

  def jrk_flag(fragment) = jr_review["flags"].find { |flag| flag["text"].include?(fragment) }
end

World(JarvisReviewKpiSteps)

Given("{string} has the portfolio company {string} reporting {string} as {string} {string} in {string} with these figures:") do |firm, company, standard, reported, period, unit, table|
  denomination, currency = unit.split(" ", 2).then { |a, b| [a, b || "INR"] }
  jrk_figures(firm, company, standard, table, reported: reported, period: period, denomination: denomination, currency: currency)
end

Given("{string} has the portfolio company {string} reporting {string} {string} in {string} with these figures:") do |firm, company, standard, period, unit, table|
  denomination, currency = unit.split(" ", 2).then { |a, b| [a, b || "INR"] }
  jrk_figures(firm, company, standard, table, period: period, denomination: denomination, currency: currency)
end

Given("{string} has the portfolio company {string} reporting the percentage {string} with these figures:") do |firm, company, standard, table|
  jrk_figures(firm, company, standard, table, data_type: "percentage", denomination: nil, currency: nil)
end

# The firm's own RAG rule for a company's KPI: red below the red threshold, green at the green one (higher is better)
# (comparator nil: the mapping default is "Budget", which would judge the figure as a ratio of its budget, not on the figure itself)
Given("{string} has the portfolio company {string} reporting {string} with a red threshold of {int} and a green one of {int} with these figures:") do |firm, company, standard, red, green, table|
  jrk_figures(firm, company, standard, table, rag: { rag_direction: "higher_is_better", rag_comparator_tag: nil, rag_red_threshold: red, rag_green_threshold: green })
end

Given("{string} has a portfolio company {string} that has reported no KPIs") { |firm, company| jrk_company(firm, company) }

Given("the portfolio company {string} is held by the fund {string}") do |company, fund_name|
  fund = jarvis_fund(fund_name)
  investor = Investor.find_by!(investor_name: company)
  aggregate = AggregatePortfolioInvestment.new(entity: fund.entity, fund: fund, portfolio_company: investor)
  aggregate.save!(validate: false)
  holding = PortfolioInvestment.new(entity: fund.entity, fund: fund, portfolio_company: investor, portfolio_company_name: company, investment_date: 1.year.ago.to_date,
                                    amount_cents: 100_000_00, quantity: 10, aggregate_portfolio_investment: aggregate, excused_folio_ids: [])
  holding.save!(validate: false)
  aggregate.update_columns(quantity: 10, bought_quantity: 10) # still held: a company with nothing left is not compared
end

Given("the portfolio company {string} is no longer held by the fund {string}") do |company, fund_name|
  fund = jarvis_fund(fund_name)
  investor = Investor.find_by!(investor_name: company)
  AggregatePortfolioInvestment.new(entity: fund.entity, fund: fund, portfolio_company: investor).tap { |a| a.save!(validate: false) }
                              .update_columns(quantity: 0, bought_quantity: 10, sold_amount_cents: 500_000)
end

Given("{string} has the portfolio company {string} reporting {string} {string} in {string} with these {word} figures:") do |firm, company, standard, period, unit, kind, table|
  denomination, currency = unit.split(" ", 2).then { |a, b| [a, b || "INR"] }
  options = { "unapproved" => { status: "unapproved" }, "auto-calculated" => { source: Kpi::AUTO_CUMULATION_SOURCE } }.fetch(kind)
  jrk_figures(firm, company, standard, table, period: period, denomination: denomination, currency: currency, **options)
end

Given("{string} has the portfolio company {string} reporting {string} {string} in crores with no currency set with these figures:") do |firm, company, standard, period, table|
  jrk_figures(firm, company, standard, table, period: period, currency: nil)
end

Given("the other firm {string} has a fund {string}") { |firm, name| jarvis_fund(name, firm) }

Given("the review reads at most {int} KPI figures") { |count| stub_const("JarvisReviewPack::KpiComparison::READ_LIMIT", count) }

When("Meera asks Jarvis to compare the KPIs {string} across her portfolio companies") do |names|
  jv_tool("start_review", { kind: "kpi_comparison", kpis: names.split(", ") })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to compare the default KPIs across her portfolio companies") do
  jv_tool("start_review", { kind: "kpi_comparison" })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to compare the KPIs {string} across the fund {string}") do |names, fund_name|
  jv_tool("start_review", { kind: "kpi_comparison", id: Fund.find_by!(name: fund_name).id, kpis: names.split(", ") })
  @jr_told = @jarvis_json["for_model"]
end

Then("the review has a {string} flag in {string} saying {string}") do |severity, section, text|
  flag = jr_review["flags"].find { |f| f["severity"] == severity && f["section"] == section && f["text"].include?(text) }
  expect(flag).to be_present, jr_review["flags"].map { |f| "#{f['severity']} #{f['section']}: #{f['text']}" }.inspect
end

Then("the review's KPI flags do not mention {string}") do |text|
  expect(jr_review["flags"].pluck("text").grep(/#{Regexp.escape(text)}/)).to be_empty
end

Then("the review has the fact {string} with the number {float}") do |label, number|
  fact = jr_review["facts"].find { |f| f["label"] == label }
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect(fact["value"].to_f).to eq(number)
end

Then("the flag saying {string} cites the fact {string}") do |text, label|
  flag = jrk_flag(text)
  expect(flag).to be_present
  labels = flag["fact_ids"].map { |id| jr_review["facts"].find { |f| f["id"] == id }&.fetch("label") }
  expect(labels).to include(label)
end

Then("the review has no flags") { expect(jr_review["flags"]).to be_empty }

# The KPI screen is a firm switch (KpiPolicy#index? reads enable_kpis); without it the KPI tool reads as empty for everyone
Given("{string} has the KPI screens switched on") do |firm_name|
  firm = jarvis_firm(firm_name)
  firm.permissions.set(:enable_kpis)
  firm.save!(validate: false)
end

# The comparison judges "late" against today, and the figures are dated; freeze the clock so the scenarios do not age
Given("it is {word} for the KPI comparison review") do |date|
  travel_to(Time.zone.parse("#{date} 12:00"))
  @jrk_clock_frozen = true
end

# Only the KPI review scenarios freeze the clock; other features keep their own time handling
After { travel_back if @jrk_clock_frozen }
