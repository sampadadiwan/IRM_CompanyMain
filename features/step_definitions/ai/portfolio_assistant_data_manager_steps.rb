# frozen_string_literal: true

# Step definitions for portfolio_assistant_data_manager.feature and
# portfolio_assistant_output_formatting.feature -- exercise
# PortfolioAssistantDataManager, PortfolioAssistant, BaseAssistant#clean_response, and
# MarkdownHelper#markdown_to_html directly (no LLM round-trip), mirroring the style of
# portfolio_assistant_steps.rb.

Given('the portfolio assistant data manager is initialized for the user') do
  # PortfolioAssistantDataManager scopes every query through Pundit.policy_scope(@user,
  # Investor), which for a plain employee only returns investors with an explicit
  # AccessRight (InvestorPolicy::Scope#resolve -> for_employee). company_admin gets the
  # simpler entity-wide "where(entity_id: user.entity_id)" branch instead, which is what
  # these scenarios need without having to wire up individual AccessRight fixtures.
  @user.add_role(:company_admin)
  @data_manager = PortfolioAssistantDataManager.new(user: @user)
end

Given('the portfolio company has a valuation of {int} cents per share') do |per_share_value_cents|
  instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: @portfolio_company)
  @valuation = FactoryBot.create(:valuation, owner: @portfolio_company, entity: @entity,
                                             investment_instrument: instrument, valuation_date: Time.zone.today,
                                             per_share_value_cents: per_share_value_cents)
end

When('I list valuations with no portfolio_company_id') do
  @valuations = @data_manager.list_valuations(portfolio_company_id: nil)
end

Then("the valuations should include the portfolio company's valuation") do
  expect(@valuations.pluck(:id)).to include(@valuation.id)
end

Given('the portfolio company has a portfolio investment') do
  # PortfolioInvestment has derived fields (net_amount_cents, aggregate_portfolio_investment,
  # etc.) that only get computed by the PortfolioInvestmentCreate operation's steps, not by
  # a plain FactoryBot.create -- mirrors the working pattern in validation_rules.rb.
  fund = FactoryBot.create(:fund, entity: @entity, currency: 'INR')
  instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: @portfolio_company,
                                                         currency: 'INR')
  pi = FactoryBot.build(:portfolio_investment, fund: fund, entity: @entity, portfolio_company: @portfolio_company,
                                               investment_instrument: instrument, investment_date: Time.zone.today,
                                               ex_expenses_base_amount_cents: 1_000_000, quantity: 100)
  result = PortfolioInvestmentCreate.call(portfolio_investment: pi)
  raise "Failed to create portfolio investment: #{pi.errors.full_messages}" if result.failure?

  @portfolio_investment = pi
end

When('I list portfolio investments with no portfolio_company_id') do
  @portfolio_investments = @data_manager.list_portfolio_investments(portfolio_company_id: nil)
end

Then("the portfolio investments should include the portfolio company's investment") do
  expect(@portfolio_investments.pluck(:id)).to include(@portfolio_investment.id)
end

Given('the portfolio company has a document named {string}') do |name|
  @document = FactoryBot.create(:document, entity: @entity, owner: @portfolio_company, user: @user, name: name)
end

When('I list documents with no portfolio_company_id') do
  @documents = @data_manager.list_documents(portfolio_company_id: nil)
end

Then('the documents should include {string}') do |name|
  expect(@documents.pluck(:name)).to include(name)
end

Given('the portfolio company has a KPI {string} with no percentage change') do |kpi_name|
  mapping = FactoryBot.create(:investor_kpi_mapping, investor: @portfolio_company, entity: @entity,
                                                     reported_kpi_name: kpi_name, standard_kpi_name: kpi_name)
  kpi_report = FactoryBot.create(:kpi_report, entity: @entity, portfolio_company: @portfolio_company,
                                              user: @user, as_of: Time.zone.today.beginning_of_month)
  @kpi = FactoryBot.create(:kpi, kpi_report: kpi_report, entity: @entity, portfolio_company: @portfolio_company,
                                 name: kpi_name, value: '100', percentage_change: nil,
                                 investor_kpi_mapping: mapping)
end

Given('the portfolio company has a KPI {string} last reported {int} months ago') do |kpi_name, months|
  mapping = FactoryBot.create(:investor_kpi_mapping, investor: @portfolio_company, entity: @entity,
                                                     reported_kpi_name: kpi_name, standard_kpi_name: kpi_name)
  @old_as_of = months.months.ago.to_date.end_of_month
  kpi_report = FactoryBot.create(:kpi_report, entity: @entity, portfolio_company: @portfolio_company, user: @user, as_of: @old_as_of)
  FactoryBot.create(:kpi, kpi_report: kpi_report, entity: @entity, portfolio_company: @portfolio_company,
                          name: kpi_name, value: '100', investor_kpi_mapping: mapping)
end

When('I list portfolio KPIs for the portfolio company reported in the last {int} months') do |months|
  @kpis = @data_manager.list_portfolio_kpis(portfolio_company_ids: [@portfolio_company.id],
                                            query: { "kpi_report_as_of_gteq" => months.months.ago.to_date })
end

Then('the KPI list should include {string} as of {int} months ago') do |kpi_name, _months|
  row = @kpis.find { |k| k[:name] == kpi_name }
  expect(row).not_to be_nil
  expect(row[:as_of]).to eq(I18n.l(@old_as_of))
end

When('I list portfolio KPIs for the portfolio company') do
  @kpis = @data_manager.list_portfolio_kpis(portfolio_company_ids: [@portfolio_company.id])
end

Then('the {string} KPI\'s percentage_change should be blank') do |kpi_name|
  row = @kpis.find { |k| k[:name] == kpi_name }
  expect(row).not_to be_nil
  expect(row[:percentage_change]).to be_nil
end

When('I get the portfolio company snapshot') do
  @snapshot = @data_manager.get_portfolio_company_snapshot(portfolio_company_id: @portfolio_company.id)
end

# Creates one portfolio investment per fund; fmv_cents is in the FUND's currency, so the
# two funds deliberately differ in currency to prove the snapshot never adds them together.
def create_fund_holding(currency, instrument_currency = currency)
  fund = FactoryBot.create(:fund, entity: @entity, currency: currency, name: "#{currency} Fund")
  instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: @portfolio_company,
                                                         currency: instrument_currency)
  pi = FactoryBot.build(:portfolio_investment, fund: fund, entity: @entity, portfolio_company: @portfolio_company,
                                               investment_instrument: instrument, investment_date: Time.zone.today,
                                               ex_expenses_base_amount_cents: 1_000_000, quantity: 100)
  result = PortfolioInvestmentCreate.call(portfolio_investment: pi)
  raise "Failed to create #{currency} holding: #{pi.errors.full_messages}" if result.failure?

  (@holdings_by_fund_currency ||= {})[currency] = pi
end

Given('the portfolio company is held by a {string} fund and a {string} fund') do |c1, c2|
  [c1, c2].each { |c| create_fund_holding(c) }
end

# Both funds buy an instrument in the SAME currency: the old grouping (by instrument currency) would
# return one total adding USD cents to INR; grouping by the fund's currency returns two
Given('the portfolio company is held by a {string} fund and a {string} fund, both buying {string} instruments') do |c1, c2, instrument_currency|
  [c1, c2].uniq.reject { |c| c == instrument_currency }.each do |fund_currency|
    ExchangeRate.create!(entity_id: @entity.id, from: instrument_currency, to: fund_currency, rate: 0.012, as_of: Time.zone.today - 1)
  end
  [c1, c2].each { |c| create_fund_holding(c, instrument_currency) }
end

Given('the portfolio company is held by a {string} fund only') do |c1|
  create_fund_holding(c1)
end

Then("the snapshot should report one FMV per fund in that fund's own currency") do
  rows = @snapshot[:fmv_by_fund]
  expect(rows.size).to eq(@holdings_by_fund_currency.size)
  @holdings_by_fund_currency.each do |currency, pi|
    row = rows.find { |r| r[:fund_id] == pi.fund_id }
    expect(row[:currency]).to eq(currency)
    expect(row[:fmv]).to eq(Money.new(pi.reload.fmv_cents, currency).format)
    expect(row[:holdings]).to eq(1)
  end
  expect(@snapshot[:fmv_note]).to include('Never add')
end

Then('the snapshot should have no cross-fund current_fmv') do
  expect(@snapshot).not_to have_key(:current_fmv)
end

# An employee's PortfolioInvestment scope is driven by fund access rights, so a fund without one must
# not appear in the snapshot by name, id or value.
Given('an employee who can read only the {string} fund and the portfolio company') do |currency|
  @limited_user = FactoryBot.create(:user, entity: @entity)
  @limited_user.add_role(:employee)
  visible_pi = @holdings_by_fund_currency.fetch(currency)
  AccessRight.create!(entity: @entity, owner: visible_pi.fund, user_id: @limited_user.id, notify: false, permissions: [:read])
  # Investor scope for an employee goes through an access right on the company itself
  AccessRight.create!(entity: @entity, owner: @portfolio_company, user_id: @limited_user.id, notify: false, permissions: [:read])
  @limited_data_manager = PortfolioAssistantDataManager.new(user: @limited_user)
end

When('the employee gets the portfolio company snapshot') do
  @snapshot = @limited_data_manager.get_portfolio_company_snapshot(portfolio_company_id: @portfolio_company.id)
  raise "snapshot refused: #{@snapshot}" unless @snapshot.is_a?(Hash)
end

Then('the snapshot should list only the {string} fund') do |currency|
  pi = @holdings_by_fund_currency.fetch(currency)
  expect(@snapshot[:fmv_by_fund].pluck(:fund_id)).to eq([pi.fund_id])
  expect(@snapshot[:fmv_by_fund].first).to include(:invested)
end

When('I sum fmv of the portfolio company investments across funds') do
  @aggregate = @data_manager.list_portfolio_investments(portfolio_company_id: @portfolio_company.id,
                                                        aggregate: 'sum', query: { aggregate_field: 'fmv' })
end

Then('the sum should be one total per fund currency') do
  totals = @aggregate[:totals_by_currency].to_h { |t| [t[:currency], t[:total]] }
  # One total per fund currency, each equal to that fund's stored FMV in major units (never mixed; totals were cents until Dec 19, 2026)
  expect(totals.keys).to match_array(@holdings_by_fund_currency.keys)
  @holdings_by_fund_currency.each do |currency, pi|
    expect(totals[currency]).to eq((pi.reload.fmv_cents / 100.0).round(2))
  end
end

Then('the snapshot should report exactly one fund FMV row') do
  expect(@snapshot[:fmv_by_fund].size).to eq(1)
end

# S-2 — cap table and KPI lookups follow the Investments and KPI screens
Given('the portfolio company has an investment in the cap table') do
  # category is pinned: the factory picks one at random, and "Self" makes the cap table group the
  # row under the firm's own name (Investment#display_category) instead of the investor's name.
  @cap_table_investment = FactoryBot.create(:investment, entity: @entity, portfolio_company: @portfolio_company,
                                                         funding_round: 'A', currency: @entity.currency, category: 'Other')
end

Given('the Investments module is switched off for the user') do
  @user.permissions.unset(:enable_investments)
  @user.save!
end

When('I ask for the cap table of the portfolio company') do
  @cap_table = @data_manager.get_cap_table(portfolio_company_id: @portfolio_company.id)
end

Then('the cap table should not be refused') do
  expect(@cap_table).to be_a(Array)
end

# A refusal is a String and an empty table is []: the investment's own row has to be in it
Then("the cap table should list the investment's investor") do
  # The saved name: a callback can rename the investor
  expect(@cap_table.pluck(:grouping_field)).to include(@cap_table_investment.reload.investor_name)
end

Then('the cap table answer should be {string}') do |message|
  expect(@cap_table).to eq(message)
end

Then('the investments in the cap table should be empty for the portfolio company') do
  rows = @data_manager.get_investments_in_cap_table(portfolio_company_ids: [@portfolio_company.id])
  expect(rows).to be_empty
end

# A KPI the KPI screen hides: the KPI scope lists firm-level rows only (owner_id nil)
Given('the portfolio company has a KPI {string} the KPI screen hides') do |kpi_name|
  mapping = FactoryBot.create(:investor_kpi_mapping, investor: @portfolio_company, entity: @entity,
                                                     reported_kpi_name: kpi_name, standard_kpi_name: kpi_name)
  # One KPI report per company and period (KpiReport validates it): the visible KPI's report when there is one,
  # which is what made this step fail with "A KPI Report for this period already exists" when it created a second
  kpi_report = @kpi&.kpi_report || FactoryBot.create(:kpi_report, entity: @entity, portfolio_company: @portfolio_company,
                                                                  user: @user, as_of: Time.zone.today.beginning_of_month)
  kpi = FactoryBot.create(:kpi, kpi_report: kpi_report, entity: @entity, portfolio_company: @portfolio_company,
                                name: kpi_name, value: '100', investor_kpi_mapping: mapping)
  kpi.update_columns(owner_id: @entity.id)
end

Then('the KPI list should include {string} and not {string}') do |shown, hidden|
  names = @kpis.pluck(:name)
  expect(names).to include(shown)
  expect(names).not_to include(hidden)
end

Then('the KPI list should be empty') do
  expect(@kpis).to be_empty
end

When('I bound a query relation with no explicit limit') do
  @bounded_relation = @data_manager.send(:bounded_limit, Investor.all, nil)
end

When('I bound a query relation with an explicit limit of {int}') do |limit|
  @bounded_relation = @data_manager.send(:bounded_limit, Investor.all, limit)
end

Then('the resulting SQL should apply the default query limit of {int}') do |limit|
  expect(@bounded_relation.to_sql).to include("LIMIT #{limit}")
end

Then('the resulting SQL should apply a limit of {int}') do |limit|
  expect(@bounded_relation.to_sql).to include("LIMIT #{limit}")
end

When('I ask PortfolioAssistant for its default report queries') do
  @report_queries = PortfolioAssistant.new(user: @user).default_report_queries
end

Then('it should return more than one query') do
  expect(@report_queries.size).to be > 1
end

Given('there is a chat response with content {string}') do |content|
  @response = RubyLLM::Message.new(role: :assistant, content: content)
end

Given('there is a chat response with the following content:') do |content|
  @response = RubyLLM::Message.new(role: :assistant, content: content)
end

When('the assistant cleans the response') do
  @response = PortfolioAssistant.new(user: @user).send(:clean_response, @response)
end

Then('the response content should equal {string}') do |expected|
  expect(@response.content).to eq(expected)
end

When('I render the markdown {string} to HTML') do |markdown|
  helper = Object.new.extend(MarkdownHelper)
  @rendered_html = helper.markdown_to_html(markdown)
end

Then('the rendered HTML should include {string}') do |expected|
  expect(@rendered_html).to include(expected)
end

Then('the rendered HTML should not include {string}') do |unexpected|
  expect(@rendered_html).not_to include(unexpected)
end

When('I call list_portfolio_companies with scope {string}') do |scope|
  @data_manager.list_portfolio_companies(scope: scope)
end

Then('the portfolio company {string} should still exist') do |name|
  expect(Investor.where(investor_name: name)).to be_any
end

When('I call list_documents with scope {string}') do |scope|
  @data_manager.list_documents(scope: scope)
end

Then('the document {string} should still exist') do |name|
  expect(Document.where(name: name)).to be_any
end
