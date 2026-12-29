# Steps of the portfolio, deal and KPI lists in features/rust_lists: the records those lists show, and the checks funds.feature did not need.
# Reuses rust_list_steps.rb, grid_columns_inline_settings_steps.rb and grid_columns_hand_built_lists_steps.rb
# (open a page, sort, search, filter, columns panel, headings, "I am signed in as a plain employee of my firm").

module RustListsPortfolioSteps
  # A second firm, for the rows that must never show
  def rlp_other_firm
    @rlp_other_firm ||= FactoryBot.create(:entity, entity_type: "Investment Fund", currency: "INR", name: "Other Capital Partners")
  end

  def rlp_other_user
    @rlp_other_user ||= FactoryBot.create(:user, entity: rlp_other_firm)
  end

  # The firm's portfolio company of that name, made when it is not there yet
  def rlp_company(name, firm = @entity)
    Investor.find_by(entity: firm, investor_name: name) || begin
      investor_entity = FactoryBot.create(:entity, entity_type: "Company", name: "#{name} #{firm.id}")
      FactoryBot.create(:investor, entity: firm, investor_entity:, investor_name: name, category: "Portfolio Company")
    end
  end

  def rlp_instrument(company, name = "#{company.investor_name} Equity")
    InvestmentInstrument.find_by(entity: company.entity, portfolio_company: company, name:) ||
      FactoryBot.create(:investment_instrument, entity: company.entity, portfolio_company: company, name:)
  end

  # A purchase, saved the way the app saves one: it also makes or updates the holding (the aggregate)
  def rlp_buy(fund, company, quantity:, cents:)
    investment = FactoryBot.build(:portfolio_investment, entity: fund.entity, fund:, portfolio_company: company, quantity:,
                                                         investment_instrument: rlp_instrument(company), ex_expenses_base_amount_cents: cents,
                                                         investment_date: Date.new(2025, 4, 15), sector: "Tech", notes: "Bought #{company.investor_name}")
    result = PortfolioInvestmentCreate.call(portfolio_investment: investment)
    raise "Purchase not saved: #{investment.errors.full_messages}" unless result.success?
  end

  def rlp_fund(name) = Fund.find_by!(entity: @entity, name:)

  # An investor of the firm, for its deals
  def rlp_investor(name, firm = @entity)
    Investor.find_by(entity: firm, investor_name: name) || begin
      investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} #{firm.id}")
      FactoryBot.create(:investor, entity: firm, investor_entity:, investor_name: name, category: "Lead Investor")
    end
  end

  # An investor in a deal, without the steps a background job would add from the deal's templates
  def rlp_deal_investor(deal, name, position = 1)
    investor = rlp_investor(name, deal.entity)
    FactoryBot.create(:deal_investor, deal:, investor:, entity: deal.entity, status: "Active", skip_activity_generation: true,
                                      primary_amount_cents: position * 100_000_000)
  end

  def rlp_kpi_report(company, as_of, notes: nil, user: @user)
    FactoryBot.create(:kpi_report, entity: company.entity, portfolio_company: company, user:, as_of:, period: "Month",
                                   tag_list: "Actual", notes: notes || "Report of #{company.investor_name}")
  end

  # Look-only access of the signed-in user to one record
  def rlp_grant_read(owner)
    AccessRight.create!(entity: @entity, owner:, user_id: @user.id, notify: false, permissions: [:read])
    @user.reload
  end
end
World(RustListsPortfolioSteps)

# --- Portfolio: holdings, purchases, income, instruments, valuations --------------------------------------------

# Each company in the list is bought a little bigger than the one before, so sorting by a number has one right answer
Given("my firm's fund {string} bought the companies {string}") do |fund_name, companies|
  rl_list(companies).each.with_index(1) do |company, position|
    rlp_buy(rlp_fund(fund_name), rlp_company(company), quantity: position * 100, cents: position * 10_000_000)
  end
end

Given("another firm's fund bought the company {string}") do |company|
  fund = FactoryBot.create(:fund, entity: rlp_other_firm, name: "Other Firm Fund", currency: "INR")
  rlp_buy(fund, rlp_company(company, rlp_other_firm), quantity: 100, cents: 10_000_000)
end

# "Acme Robotics: 5000 Dividend, ...": income received on the holding in that company
Given("the holdings received the income {string}") do |list|
  rl_list(list).each do |entry|
    company, amount, tag = entry.match(/\A(.+): (\d+) (.+)\z/).captures
    holding = AggregatePortfolioInvestment.find_by!(portfolio_company_name: company)
    FactoryBot.create(:portfolio_cashflow, entity: holding.entity, fund: holding.fund, portfolio_company: holding.portfolio_company,
                                           investment_instrument: holding.investment_instrument, aggregate_portfolio_investment: holding,
                                           payment_date: Date.new(2025, 8, 5), amount: amount.to_d, tag:, notes: "Paid by #{company}")
  end
end

Given("my firm has the instruments {string} of the company {string}") do |names, company|
  rl_list(names).each { |name| rlp_instrument(rlp_company(company), name) }
end

Given("another firm has the instrument {string}") do |name|
  rlp_instrument(rlp_company("Other Firm Company", rlp_other_firm), name)
end

# One valuation per name, each a month later and dearer than the one before
Given("the company {string} has the valuations {string}") do |company_name, names|
  company = rlp_company(company_name)
  rl_list(names).each.with_index(1) do |name, position|
    FactoryBot.create(:valuation, entity: @entity, owner: company, investment_instrument: rlp_instrument(company), name:, report: nil,
                                  valuation_date: Date.new(2025, 1, 31) >> position, per_share_value_cents: position * 100_000)
  end
end

# A price a feed brought in, not typed by a user
Given("the company {string} has the market price {string}") do |company_name, name|
  company = rlp_company(company_name)
  FactoryBot.create(:valuation, entity: @entity, owner: company, investment_instrument: rlp_instrument(company), name:, report: nil,
                                valuation_date: Date.new(2025, 5, 31), source: "market")
end

Given("another firm has the valuation {string}") do |name|
  company = rlp_company("Other Firm Company", rlp_other_firm)
  FactoryBot.create(:valuation, entity: rlp_other_firm, owner: company, investment_instrument: rlp_instrument(company), name:, report: nil,
                                valuation_date: Date.new(2025, 6, 30))
end

# --- Investments of a portfolio company (its cap table) ---------------------------------------------------------

# Each investor holds more than the one before
Given("the company {string} has investments by {string}") do |company_name, investors|
  company = rlp_company(company_name)
  rl_list(investors).each.with_index(1) do |investor_name, position|
    FactoryBot.create(:investment, entity: @entity, portfolio_company: company, investor_name:, category: "Other", investment_type: "Equity",
                                   funding_round: "Series A", quantity: position * 100, price_cents: 1_000_000, currency: "INR",
                                   investment_date: Date.new(2025, 1, 1) + position)
  end
end

Given("the company {string} has {int} more investments") do |company_name, count|
  company = rlp_company(company_name)
  count.times do |i|
    FactoryBot.create(:investment, entity: @entity, portfolio_company: company, investor_name: "Extra Investor #{i + 1}", category: "Other",
                                   investment_type: "Equity", funding_round: "Seed", currency: "INR")
  end
end

Given("another firm has an investment by {string}") do |investor_name|
  FactoryBot.create(:investment, entity: rlp_other_firm, portfolio_company: rlp_company("Other Firm Company", rlp_other_firm),
                                 investor_name:, currency: "INR")
end

# --- Deals ------------------------------------------------------------------------------------------------------

# Each deal is bigger than the one before
Given("my firm has the deals {string}") do |names|
  rl_list(names).each.with_index(1) do |name, position|
    FactoryBot.create(:deal, entity: @entity, name:, amount_cents: position * 100_000_000, currency: "INR", status: "Open", tags: "Tag#{position}")
  end
end

Given("another firm has the deal {string} with the investor {string}") do |name, investor|
  deal = FactoryBot.create(:deal, entity: rlp_other_firm, name:, currency: "INR")
  deal_investor = rlp_deal_investor(deal, investor)
  FactoryBot.create(:deal_activity, deal:, deal_investor:, title: "Step of #{name}", sequence: 1, days: 1, status: "Incomplete", completed: "No")
end

Given("the deal {string} has the investors {string}") do |deal_name, investors|
  deal = Deal.find_by!(entity: @entity, name: deal_name)
  rl_list(investors).each.with_index(1) { |investor, position| rlp_deal_investor(deal, investor, position) }
end

# The steps of the deal's one investor, in this order
Given("the deal {string} has the steps {string} for the investor {string}") do |deal_name, titles, investor|
  deal = Deal.find_by!(entity: @entity, name: deal_name)
  deal_investor = deal.deal_investors.find_by(investor: rlp_investor(investor)) || rlp_deal_investor(deal, investor)
  rl_list(titles).each.with_index(1) do |title, sequence|
    FactoryBot.create(:deal_activity, deal:, deal_investor:, title:, sequence:, days: 5, status: "Incomplete", completed: "No",
                                      by_date: Date.new(2025, 9, 1))
  end
end

Given("I was given access to the deal {string} to look only") do |name|
  rlp_grant_read(Deal.find_by!(entity: @entity, name:))
end

# --- KPIs -------------------------------------------------------------------------------------------------------

# One monthly report per company, each a month later than the one before
Given("my firm has KPI reports of the companies {string}") do |companies|
  rl_list(companies).each.with_index(0) { |company, position| rlp_kpi_report(rlp_company(company), Date.new(2025, 6, 30) >> position) }
end

Given("the company {string} has {int} more KPI reports") do |company, count|
  count.times { |i| rlp_kpi_report(rlp_company(company), Date.new(2025, 6, 1) + i, notes: "Extra report #{i + 1}") }
end

Given("another firm has a KPI report of the company {string} with the KPI {string}") do |company_name, kpi|
  company = rlp_company(company_name, rlp_other_firm)
  report = rlp_kpi_report(company, Date.new(2025, 6, 30), user: rlp_other_user)
  mapping = FactoryBot.create(:investor_kpi_mapping, entity: rlp_other_firm, investor: company, reported_kpi_name: kpi, standard_kpi_name: kpi)
  FactoryBot.create(:kpi, entity: rlp_other_firm, kpi_report: report, portfolio_company: company, name: kpi, investor_kpi_mapping: mapping)
end

# "Revenue: 100, ...": KPIs of the company's first report, each with its mapping
Given("the report of the company {string} has the KPIs {string}") do |company_name, list|
  company = rlp_company(company_name)
  report = KpiReport.find_by!(entity: @entity, portfolio_company: company)
  rl_list(list).each.with_index(1) do |entry, position|
    name, value = entry.split(":").map(&:strip)
    mapping = InvestorKpiMapping.find_by(entity: @entity, investor: company, standard_kpi_name: name) ||
              FactoryBot.create(:investor_kpi_mapping, entity: @entity, investor: company, reported_kpi_name: name, standard_kpi_name: name, position:)
    FactoryBot.create(:kpi, entity: @entity, kpi_report: report, portfolio_company: company, name:, value: value.to_d, display_value: nil,
                            notes: "Note on #{name}", investor_kpi_mapping: mapping)
  end
end

# "Revenue as Sales, ...": the name in the company's reports, and the firm's own name for it, in this order
Given("the company {string} has the KPI mappings {string}") do |company_name, list|
  company = rlp_company(company_name)
  rl_list(list).each.with_index(1) do |entry, position|
    reported, standard = entry.split(" as ")
    FactoryBot.create(:investor_kpi_mapping, entity: @entity, investor: company, reported_kpi_name: reported, standard_kpi_name: standard,
                                             category: "Income Statement", position:)
  end
end

# --- Fund ratio runs and their templates ------------------------------------------------------------------------

Given("my firm has the ratio run templates {string}") do |names|
  rl_list(names).each.with_index(1) do |name, position|
    FactoryBot.create(:fund_ratio_run_template, entity: @entity, user: @user, name:, position:, tags: ["Tag#{position}"])
  end
end

# A run a month, each made by its template, the later ones created later
Given("the ratio run templates {string} were run") do |names|
  rl_list(names).each.with_index(1) do |name, position|
    template = FundRatioRunTemplate.find_by!(entity: @entity, name:)
    FundRatioRun.create!(entity: @entity, user: @user, fund_ratio_run_template: template, run_type: "cross-portfolio", sectors: ["Sector#{position}"],
                         end_date: Date.new(2025, 2, 28) >> position, created_at: Time.zone.local(2025, 9, position, 10))
  end
end

Given("another firm has the ratio run template {string}, already run") do |name|
  template = FactoryBot.create(:fund_ratio_run_template, entity: rlp_other_firm, user: rlp_other_user, name:)
  FundRatioRun.create!(entity: rlp_other_firm, user: rlp_other_user, fund_ratio_run_template: template, run_type: "cross-fund", end_date: Date.new(2025, 3, 31))
end

Given("my firm has {int} more ratio runs") do |count|
  count.times do |i|
    FundRatioRun.create!(entity: @entity, user: @user, run_type: "cross-portfolio", sectors: ["Extra#{i + 1}"], end_date: Date.new(2024, 12, 31),
                         created_at: Time.zone.local(2025, 1, 1) + i.minutes)
  end
end

# --- What the page shows ----------------------------------------------------------------------------------------

# The deals page has cards, not a table, until the user picks the grid
Then("the deal cards should be {string} and come from the app being tested") do |names|
  # Wait for the number of cards first: right after a click a single look at the page can take many seconds, on either app
  expect(page).to have_css(".investment-opportunity-card .company-title", count: rl_list(names).size, wait: 45)
  gcs_eventually { all(".investment-opportunity-card .company-title", wait: 0).map { |title| title.text.squish }.sort == rl_list(names).sort }
  drawn_by_rust = page.has_css?("#rendered-by-rust", visible: :all, wait: 0)
  expect(drawn_by_rust ? "Rust" : "Rails").to eq(RustBackend.enabled? ? "Rust" : "Rails")
end

When("I follow the tag {string} on a deal card") do |tag|
  find(".investment-opportunity-card .tags-section a", text: tag).click
end

# On a list of funds' records the panel starts with a fund row of its own (All Funds): leave it, and fill in the first condition below it
When("I filter the list of all funds where {string} {string} {string}") do |attribute, predicate, value|
  within(".show_filter", match: :first) do
    find("select.attribute-select").find("option[value='#{attribute}']").select_option
    find("select.predicate-select:not([disabled])").find("option[value='#{predicate}']").select_option
    find(".value-field-text input").fill_in(with: value)
    find(".search-button").click
  end
end

# DataTables' own "nothing here" row counts as a row: ask for that row instead of counting to 0
Then("the {string} list should be empty") do |table_id|
  expect(page).to have_css("table##{table_id} tbody td.dt-empty, table##{table_id} tbody td.dataTables_empty", wait: 20)
end

When("I choose the grid view of the deals") do
  find("#deals_grid_view").click
  expect(page).to have_css("table#deals", wait: 20)
end

# A row's Actions menu: open it, read its entries, close it again
Then("the Actions menu of the row {string} in the {string} list should offer {string}") do |name, table_id, labels|
  menu = find("table##{table_id} tbody tr", text: name).find("button.dropdown-toggle")
  menu.click
  expect(page).to have_css(".dropdown-menu.show .dropdown-item", wait: 10)
  expect(all(".dropdown-menu.show .dropdown-item").map { |item| item.text.squish }).to eq(rl_list(labels))
  menu.click
end

# The ratio pages' tables have no id: the page's only list is meant
Then("the page's only table should have the headings {string}") do |labels|
  gcs_eventually { all("table thead th", wait: 0).map { |th| gcs_heading_text(th) }.compact_blank == rl_list(labels) }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "headings were #{all('table thead th').map { |th| gcs_heading_text(th) }.inspect}"
end

Then("the page's only table should list exactly {string} in this order") do |names|
  rows = nil
  gcs_eventually do
    rows = rl_texts("table tbody tr")
    rows.size == rl_list(names).size && rows.zip(rl_list(names)).all? { |row, name| row.include?(name) }
  end
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "rows were #{rows.inspect}"
end

When("I sort the page's only table by {string}") do |heading|
  find("table thead th", text: heading, match: :first).click
end

Then("the page's only table should have {int} row(s)") do |count|
  expect(page).to have_css("table tbody tr", count:, wait: 20)
end

# Every row counts, so a row too many fails too: "the list should show A and not B" lets a third one pass
Then("the {string} list should have exactly the rows of {string}") do |table_id, names|
  expected = rl_list(names)
  gcs_eventually { rl_rows(table_id).size == expected.size && rl_shown(table_id, expected).sort == expected.sort }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "rows were #{rl_rows(table_id).inspect}"
end

# The search box asks the search index, which the suite leaves empty: fill this run's own index with the records made so far
Given("the search index holds the {string} records") do |model_name|
  index = "#{model_name}Index".constantize
  index.purge!
  index.import!
end
