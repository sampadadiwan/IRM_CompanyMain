# Step definitions for features/demo_data/demo_entity.feature — the irm:seed_demo_entity rake task's builder
require Rails.root.join("lib/tasks/support/demo_entity").to_s

module DemoEntityWorld
  DEMO_NAME = "Cucumber Demo Capital".freeze

  # Runs the builder and keeps what it printed and why it stopped, if it did. The open-ended fund has its own rake task.
  def run_demo_entity(execute:, gemini_key: "test-gemini-key", currency: "INR")
    @demo_out = StringIO.new
    @demo_error = nil
    builder = DemoEntity.new(name: DEMO_NAME, currency:, execute:, gemini_key:, open_fund: false, out: @demo_out)
    builder.run
    builder
  rescue RuntimeError, ArgumentError => e
    @demo_error = e
    nil
  end

  # A firm nobody seeded, with what the debt fund needs switched on
  def own_firm
    Entity.create!(name: "Own Firm Capital", entity_type: "Investment Fund", primary_email: "ops@own-firm.test", currency: "INR", units: "Crores").tap do |firm|
      (Entity.permissions.keys - %i[enable_debt_funds enable_ckyc enable_unused enable_passkey_sudo]).each { |flag| firm.permissions.set(flag) }
      firm.save!(validate: false)
    end
  end

  def demo_folio(folio_id) = @demo.fund_one.fund.capital_commitments.find_by!(folio_id:)

  def demo_remittance(folio_id, call)
    demo_folio(folio_id).capital_remittances.joins(:capital_call).find_by("capital_calls.name LIKE ?", "#{call} %")
  end

  # The fund-level TVPI of a fund's latest quarter close
  def demo_tvpi(book)
    # Without the published scenario's rows: they are projections, dated in the future
    FundRatio.default.where(fund: book.fund, capital_commitment_id: nil, name: "TVPI").order(:end_date).last.value
  end
end
World(DemoEntityWorld)

When('the demo entity task runs as a dry run') { run_demo_entity(execute: false) }

When('the demo entity task runs without a Gemini key') do
  allow(Rails.application.credentials).to receive(:[]).and_call_original
  allow(Rails.application.credentials).to receive(:[]).with("GOOGLE_GEMINI_API_KEY").and_return(nil)
  run_demo_entity(execute: true, gemini_key: nil)
end

When('the demo entity task builds the firm') do
  @demo = run_demo_entity(execute: true)
  expect(@demo_error).to be_nil, "#{@demo_error&.message}\n#{@demo_out.string}"
end

When('the demo entity task runs in {string}') { |currency| run_demo_entity(execute: true, currency:) }

When('the demo entity task builds the firm in {string}') do |currency|
  @demo = run_demo_entity(execute: true, currency:)
  expect(@demo_error).to be_nil, "#{@demo_error&.message}\n#{@demo_out.string}"
end

Then('the demo firm, its closed-ended funds and its ledger are in {string} on a calendar year') do |currency|
  funds = [@demo.fund_one.fund, @demo.fund_two.fund]
  expect([@demo.entity.currency, *funds.map(&:currency)].uniq).to eq([currency])
  expect(funds.map { |fund| fund.financial_statement_setting.fiscal_year_start_month }.uniq).to eq([1])
end

Then('the demo folio {string} commits {int} and {string} commits in {string}') do |folio_id, amount, foreign_folio, currency|
  expect(demo_folio(folio_id).committed_amount_cents).to eq(amount * 100)
  expect(demo_folio(foreign_folio).folio_currency).to eq(currency)
end

Then('the demo firm has no GST and no SEBI rules') do
  expect(AccountEntry.where(entity_id: @demo.entity.id).where("name LIKE ?", "%GST%")).to be_none
  packs = FundCompliancePack.where(entity: @demo.entity).map { |attached| attached.compliance_pack.name }
  expect(packs).not_to be_empty
  # Not the `all` matcher here or below: in a step, `all` is Capybara's page finder
  expect(packs.grep_v(/LPA/)).to be_empty
end

When('the demo entity task builds the firm again') { run_demo_entity(execute: true) }

Then('the demo entity output mentions {string}') { |text| expect(@demo_out.string).to include(text) }
Then('no demo entity was created') { expect(Entity.exists?(name: DemoEntityWorld::DEMO_NAME)).to be(false) }
Then('the demo entity task fails with {string}') { |text| expect(@demo_error&.message).to include(text) }

Then('every demo entity check passes') do
  failed = @demo.checks.reject(&:last).map(&:first)
  expect(failed).to be_empty
end

Then('the demo folio {string} is {string} on {string}') do |folio_id, status, call|
  expect(demo_remittance(folio_id, call).status).to eq(status)
end

Then('the demo folio {string} was not asked to pay {string}') do |folio_id, call|
  expect(demo_remittance(folio_id, call)).to be_nil
end

Then('the demo folios {string} and {string} hold the same units') do |seller, buyer|
  expect(demo_folio(buyer).total_fund_units_quantity).to be_within(1).of(demo_folio(seller).total_fund_units_quantity)
end

Then("the demo fund's TVPI is above 1 and the successor fund's is below 1") do
  expect(demo_tvpi(@demo.fund_one)).to be > 1
  expect(demo_tvpi(@demo.fund_two)).to be_between(0.5, 1).exclusive
end

Then('the written-off demo company is worth nothing and still has a cost') do
  holding = @demo.fund_one.fund.aggregate_portfolio_investments.detect { |api| api.portfolio_company_name.start_with?(@demo.local("SkillSprout")) }
  expect(holding.fmv_cents).to eq(0)
  expect(holding.cost_of_remaining_cents).to be_positive
end

# On the real screen, opened from the fund's own page, as Meera
Then("the demo credit fund's loan book, as Meera sees it, is:") do |table|
  @user = User.find_by!(entity: @demo.entity, first_name: "Meera")
  log_in(@user)
  visit fund_path(@demo.credit.fund, tab: "loans-tab")
  expect(page).to have_text("Loan book", wait: 20)
  badges = %w[current waiting].flat_map do |view|
    visit fund_loans_path(@demo.credit.fund, view:)
    find("#loan_views .nav-link.active", text: view == "current" ? "Current" : "Waiting for approval")
    all("#loans tbody tr", minimum: 1).map { |row| row.first("td").text }
  end
  table.raw.each { |borrower, status| expect(badges).to include(/\A#{Regexp.escape(borrower)}\s+#{Regexp.escape(status)}/) }
end

Then('the demo credit fund has overdue money, a loss that was written off and a loan in {string}') do |currency|
  loans = @demo.credit.fund_loans
  expect(loans.sum(:overdue_cents)).to be_positive
  expect(LoanCreditDecision.where(loan_id: loans.select(:id), kind: "write_off", status: "approved").sum(:amount_cents)).to be_positive
  expect(loans.where(currency:).pluck(:status)).to eq(["active"])
end

Then('the demo credit fund is in {string}, with a loan in {string} and a floating loan on {string}') do |currency, foreign, benchmark|
  loans = @demo.credit.fund_loans
  expect(@demo.credit.fund.currency).to eq(currency)
  expect(loans.distinct.pluck(:currency)).to contain_exactly(currency, foreign)
  expect(BenchmarkRate.where(entity: @demo.entity).distinct.pluck(:benchmark)).to eq([benchmark])
end

Then('the demo KPIs show red, amber and green against budget') do
  expect(Kpi.where(entity_id: @demo.entity.id).filter_map(&:rag_status).uniq).to match_array(%w[red amber green])
end

# How many quarters there are depends on today's date (Fund I's ledger starts on a 1 April): four to seven, all but the newest locked
Then('the demo fund has several quarters of statements, all locked but the newest') do
  sets = FinancialStatement.where(fund: @demo.fund_one.fund).order(:end_date).to_a
  expect(sets.size).to be_between(4, 7)
  expect(sets[..-2].reject(&:locked?)).to be_empty
  expect(sets.last).not_to be_locked
end

Then("the demo fund's newest statements show the bank difference and one unmapped entry") do
  newest = FinancialStatement.where(fund: @demo.fund_one.fund).order(:end_date).last
  expect(newest.cash_check["status"]).to eq("warning")
  expect(newest.unmapped_count).to eq(1)
end

Then("the demo fund's compliance breaches are {string}") do |check_keys|
  run = ComplianceRun.where(fund: @demo.fund_one.fund).order(:run_date, :id).last
  expect(ComplianceResult.where(compliance_run: run, outcome: "breach").pluck(:check_key).sort.join(", ")).to eq(check_keys)
end

Then('the demo fund has {int} computed what-if scenarios, {int} of them published') do |count, published|
  scenarios = FundScenario.where(fund: @demo.fund_one.fund).to_a
  expect(scenarios.size).to eq(count)
  expect(scenarios.map { |scenario| scenario.current_result&.status }.uniq).to eq(["ok"])
  expect(scenarios.count(&:published?)).to eq(published)
end

Then('the demo deal {string} has {int} investors and shows {string} as silent and {string} as declined') do |name, count, silent, declined|
  @deal = Deal.where(entity: @demo.entity).find_by!("name LIKE ?", "#{name}%")
  rows = @deal.deal_investors.index_by(&:investor_name)
  expect(rows.size).to eq(count)
  expect(rows.fetch(silent)).to be_stagnant
  expect(rows.fetch(declined).decline_reason).to eq("Valuation too high")
end

# On the real screen, as Meera: the grid's row menu, then each tab of the panel
Then('the panel of the demo deal investor {string} shows its details, notes, tasks, documents and users') do |name|
  row = @deal.deal_investors.find_by!(investor_name: name)
  @named_deal_investors = { name => row }
  @user = User.find_by!(entity: @demo.entity, first_name: "Meera")
  log_in(@user)
  steps %(
    When I visit the deal list view
    And I open the row actions menu for "#{name}"
    And I choose "View" from the row actions menu
  )
  within("#dealInvestorSidepanel") do
    details = find(".show_deal_investor", visible: :all, wait: 20).text(:all)
    expect(details).to include("Lead", "Kabir Shah", "Existing LP", "Wants a board seat")
    expect(page).to have_text("Term sheet agreed", wait: 20)
    { "Tasks" => "Answer the diligence questions", "Documents" => "Signed NDA", "Users" => row.investor.investor_accesses.first.email }.each do |tab, text|
      find(".nav-link", text: tab, exact_text: true).click
      expect(page).to have_text(text, wait: 20)
    end
  end
end

Then('the demo {string} notice uses the wording of the {string}') do |call, owner_type|
  capital_call = @demo.fund_one.fund.capital_calls.find_by!("name LIKE ?", "#{call} %")
  expect(capital_call.custom_notification("notify_capital_remittance").owner_type).to eq(owner_type)
end

Then('the demo firm is in sandbox mode with WhatsApp off for every investor access and user') do
  accesses = InvestorAccess.where(entity: @demo.entity)
  expect(@demo.entity.entity_setting.reload.sandbox).to be(true)
  expect(accesses.pluck(:whatsapp_enabled).uniq).to eq([false])
  expect(User.where(id: accesses.select(:user_id)).or(User.where(entity: @demo.entity)).pluck(:whatsapp_enabled).uniq).to eq([false])
end

Given('a new firm without support agents') do
  @new_firm = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Fresh Firm")
  expect(SupportAgent.where(entity_id: @new_firm.id)).to be_empty
end

When('the support agents are set up for it') do
  SupportAgentsSetupService.new(@new_firm.id, output: Logger.new(IO::NULL)).call
end

Then('it has a {string} and a {string}') do |one, other|
  expect(SupportAgent.where(entity_id: @new_firm.id).pluck(:agent_type)).to include(one, other)
end

# ---------- ONLY=debt_fund ----------

Given('a firm of its own with a fund, a repo rate and two people') do
  @own_firm = own_firm
  { "Asha" => %i[company_admin], "Dev" => %i[company_admin approver] }.each do |name, roles|
    user = User.create!(entity: @own_firm, first_name: name, last_name: "Own", email: "#{name.downcase}@own-firm.test", password: "password", accept_terms: true,
                        permissions: User.permissions.keys)
    roles.each { |role| user.add_role(role) }
  end
  Fund.create!(entity: @own_firm, name: "Own Fund I", currency: "INR", unit_types: "Class A", start_date: 1.year.ago, first_close_date: 1.year.ago)
  BenchmarkRate.create!(entity: @own_firm, benchmark: "Repo rate", rate_on: Date.new(2025, 3, 1), rate_pct: 7.25)
end

Given('a firm of its own without an approver') { @own_firm = own_firm }

When('only the debt fund is added to that firm') do
  @demo_out = StringIO.new
  @demo_error = nil
  builder = DemoEntity::DebtFundOnly.new(entity: @own_firm.reload, execute: true, out: @demo_out)
  builder.run
  @demo = builder
rescue RuntimeError => e
  @demo_error = e
end

Then("the added fund's floating loan follows {string} and the firm's repo rate is unchanged") do |benchmark|
  followed = @demo.credit.fund_loans.filter_map { |loan| loan.latest_version.terms.dig("interest", "benchmark") }
  expect(followed).to eq([benchmark])
  expect(BenchmarkRate.where(entity: @own_firm, benchmark: "Repo rate").pluck(:rate_pct)).to eq([7.25])
end

Then("the firm's administrator sees {string} in the added fund's loan book") do |borrower|
  @user = User.find_by!(entity: @own_firm, first_name: "Asha")
  log_in(@user)
  visit fund_loans_path(@demo.credit.fund, view: "current")
  expect(page).to have_css("#loans tbody tr", text: borrower, wait: 20)
end

Then('that firm has no funds and loans are still off') do
  expect(@own_firm.reload.funds).to be_none
  expect(@own_firm.permissions.enable_debt_funds?).to be(false)
end

# ---------- ONLY=spvs ----------

Given('a sandboxed demo firm with two people and SPVs off') do
  @own_firm = own_firm
  @own_firm.permissions.unset(:enable_spv)
  @own_firm.save!(validate: false)
  setting = @own_firm.entity_setting || @own_firm.build_entity_setting
  setting.update!(sandbox: true, sandbox_emails: "ops@own-firm.test", test_account: true)
  { "Asha" => %i[company_admin], "Dev" => %i[company_admin approver] }.each do |name, roles|
    user = User.create!(entity: @own_firm, first_name: name, last_name: "Own", email: "#{name.downcase}@own-firm.test", password: "password", accept_terms: true,
                        permissions: User.permissions.keys)
    roles.each { |role| user.add_role(role) }
  end
end

# What a second run could double
def demo_spv_rows
  firm = { entity_id: @own_firm.id }
  models = [Investor, InvestorKyc, SpvTemplate, Fund, InvestmentOpportunity, ExpressionOfInterest, SpvConversion, CapitalCommitment, CapitalCall, CapitalRemittancePayment, FundUnit,
            Document, InvestorEligibilityDeclaration, SpvAcknowledgement, InvestorTaxForm, SpvFiling, SpvSale]
  models.to_h { |model| [model.name, model.where(firm).count] }
end

When('only the SPVs are added to that firm') do
  @demo_out = StringIO.new
  @demo_error = nil
  @rows_before = demo_spv_rows
  @demo = DemoEntity::SpvDesk.new(entity: Entity.find(@own_firm.id), execute: true, out: @demo_out)
  @demo.run
rescue RuntimeError => e
  @demo_error = e
end

Then('the SPV {string} has {int} members, called {int} and collected {int} dollars') do |name, members, called, collected|
  expect(@demo_error).to be_nil, "#{@demo_error&.message}\n#{@demo_out.string}"
  fund = Fund.find_by!(entity_id: @own_firm.id, name:, vehicle_type: "spv", currency: "USD")
  expect(fund.capital_commitments.count).to eq(members)
  expect([fund.call_amount_cents, fund.collected_amount_cents]).to eq([called * 100, collected * 100])
end

Then('nothing was added to that firm a second time') do
  expect(@demo_error).to be_nil, "#{@demo_error&.message}\n#{@demo_out.string}"
  expect(@rows_before["SpvConversion"]).to eq(1)
  expect(demo_spv_rows).to eq(@rows_before)
end

When("the firm's administrator converts the opportunity {string} into an SPV") do |company|
  log_in(User.find_by!(entity: @own_firm, first_name: "Asha"))
  io = InvestmentOpportunity.find_by!(entity_id: @own_firm.id, company_name: company)
  visit new_investment_opportunity_spv_conversion_path(io)
  steps %(
    When I confirm the SPV
  )
  eventually { expect(io.spv_conversions.completed.count).to eq(1) }
end

Then('no demo tax number could be a real one') do
  numbers = InvestorKyc.where(entity_id: @own_firm.id).filter_map(&:PAN).map { |number| number.gsub(/[\s-]/, "").upcase }
  expect(numbers.size).to eq(8)
  # The US never issues an SSN from 000 or an EIN from 00
  expect(numbers.grep_v(/\A00\d{7}\z|\AGBDEMO/)).to be_empty
end

Then("the firm's administrator sees the members' eligibility and the filings of {string}") do |name|
  log_in(User.find_by!(entity: @own_firm, first_name: "Asha"))
  fund = Fund.find_by!(entity_id: @own_firm.id, name:)
  visit fund_spv_members_path(fund)
  expect(page).to have_text("Pinehurst Retirement Plan")
  expect(page).to have_text("Declaration waiting for review")
  # Everyone read the SPV's own words and ticked its boxes, so nobody is held back for want of an answer
  expect(page).to have_no_text("not ticked yet")
  expect(page).to have_no_text("No eligibility declaration yet")
  visit edit_spv_declaration_path(fund)
  expect(page).to have_field("declaration[intro]", with: /DEMO DATA. Specimen wording/)
  visit fund_path(fund, tab: "spv-filings-tab")
  expect(page).to have_text("New York notice", wait: 20)
  expect(page).to have_text("Overdue")
  expect(page).to have_text("Evidenced")
end

Then('that firm has no funds and SPV templates') do
  expect(Fund.where(entity_id: @own_firm.id)).to be_none
  expect(SpvTemplate.where(entity_id: @own_firm.id)).to be_none
end
