# integration-portfolio-scale — copy a mapping, connect links in bulk, CRM read-back (HubSpot, Dynamics)

Given("account {string} of {string} is ignored") do |code, name|
  IntegrationAccountMapping.find_by!(integration_connection_id: xero_connection_for(name).id, code:).set!("ignored")
end

Given("account {string} is set to Ignore") do |code|
  account_row(code).set!("ignored")
end

When("I copy the mapping of {string} on the Mapping tab") do |name|
  visit integration_connection_account_mappings_path(xero_conn)
  select xero_connection_for(name).name, from: "integration_mapping_copy_source"
  click_button "integration_mapping_copy"
end

Then("the mapped KPIs are {string}'s own") do |name|
  ids = IntegrationAccountMapping.mapped.where(integration_connection_id: xero_conn.id).distinct.pluck(:target_id)
  expect(InvestorKpiMapping.unscope(:order).where(id: ids).distinct.pluck(:investor_id)).to eq([portfolio_company(name).id])
end

Then("the copy list offers only {string}") do |name|
  options = all("#integration_mapping_copy_source option").map(&:text) - ["Copy mapping from…"]
  expect(options).to eq([name])
end

# ── Copying a fund's ledger mapping (xero_ledger_connect.feature H3) ──────────────────────────────

Given("Alpha AIF II keeps its books in CapHive with accounts {string} and a simulated Xero") do |names|
  @fund_one = @fund
  fund = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha AIF II", currency: "INR")
  FinancialStatementSetup.ensure!(fund)
  setup = FinancialStatementSetup.new(fund)
  types = { "Xero clearing" => "liability" }
  names.split(",").map(&:strip).each do |name|
    setup.place_account(FinancialStatementAccount.create!(fund:, entity_id: fund.entity_id, name:, account_type: types.fetch(name, "expense")))
  end
  fl_setting(fund).update!(go_live_date: Date.new(2026, 4, 1), enabled: true)
  @fund_two = fund
  @xl_two = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @meera).connect("xero_ledger", fund.entity_id, owner_id: fund.id).connection
  IntegrationPassJob.perform_now(@xl_two.id, "manual", @meera.id)
end

When("I copy the mapping of Alpha AIF I on Alpha AIF II's Mapping tab") do
  visit integration_connection_account_mappings_path(@xl_two)
  select xl_conn.name, from: "integration_mapping_copy_source"
  click_button "integration_mapping_copy"
end

Then("Alpha AIF II's Xero account {string} is mapped {string} to its {string}") do |code, direction, account|
  row = IntegrationAccountMapping.find_by!(integration_connection_id: @xl_two.id, code:)
  expect([row.status, IntegrationAccountMapping::DIRECTIONS[row.direction], row.target_id])
    .to eq(["mapped", direction, fl_account(account, fund: @fund_two).id])
end

Then("Alpha AIF II's clearing accounts are {string} and {string}") do |account, code|
  expect(@xl_two.reload.settings_hash.values_at("clearing_account_id", "xero_clearing_code")).to eq([fl_account(account, fund: @fund_two).id, code])
end

# ── Security (integrations_xero.feature X8, X9) ──────────────────────────────────────────────────

Given("{string} has a portfolio company {string} with a mapped Xero connection") do |tenant, name|
  entity = Entity.find_by!(name: tenant)
  set_entity_flag(entity, :enable_integrations)
  company = make_portfolio_company(entity, name)
  InvestorKpiMapping.create!(entity_id: entity.id, investor: company, reported_kpi_name: "Revenue", standard_kpi_name: "Revenue",
                             category: "Income Statement", data_type: "numeric")
  @other_xero = connect_simulated_xero(company, user: nil)
  IntegrationPassJob.perform_now(@other_xero.id, "manual", nil)
  suggestions = IntegrationAccountMapping.suggest(@other_xero)
  IntegrationAccountMapping.confirm!(@other_xero, suggestions.to_h { |s| [s.mapping_id, s.kpi_mapping_id] })
  expect(IntegrationAccountMapping.mapped.where(integration_connection_id: @other_xero.id)).to exist
end

When("I post a copy of the mapping of {string} directly") do |_name|
  page.driver.submit :post, copy_integration_connection_account_mappings_path(xero_conn), source_id: @other_xero.id
end

Then("the answer says {string}") do |text|
  expect(page.html).to include(CGI.escapeHTML(text))
end

When("an employee of my firm posts a copy of the mapping of {string} directly") do |name|
  source = xero_connection_for(name)
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  session.post copy_integration_connection_account_mappings_path(xero_conn), params: { source_id: source.id }
end
