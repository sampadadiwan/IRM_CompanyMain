# frozen_string_literal: true

# Xero · fund books for statements-only funds (openspec/changes/xero-statements-funds/business-rules.md). Reused:
# fund_ledger_steps.rb (Alpha AIF I set up — its statements, accounts and rules; Meera / Ravi), and
# integrations_xero_ledger_steps.rb (the simulated Xero, sync, Mapping tab, manual journals, Reconcile).

module IntegrationsXeroStatementsSteps
  # "Non Deal Expense · Audit Fees" / "Interest · (any name)"
  def xs_rule(label, fund: @fund)
    type, name = label.split(" · ", 2)
    FinancialStatementMappingRule.find_by!(fund_id: fund.id, entry_type: type, name: name == "(any name)" ? "" : name.to_s)
  end

  # { "type · name" => rupees } of the entries the connection wrote for a month (still there)
  def xs_entries(month = xl_month, connection: xl_conn)
    links = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "AccountEntry", external_type: XeroStatementsInbound.link_type(month))
    AccountEntry.where(id: links.map(&:local_id)).to_h { |e| ["#{e.entry_type} · #{e.name}", (e.amount_cents.to_d / 100).to_i] }
  end

  def xs_entry_records(month = xl_month)
    links = IntegrationRecordLink.where(integration_connection_id: xl_conn.id, local_type: "AccountEntry", external_type: XeroStatementsInbound.link_type(month))
    AccountEntry.where(id: links.map(&:local_id)).order(:id).to_a
  end

  def xs_pairs(text)
    text.split(/,\s+/).to_h do |pair|
      name, amount = pair.split("=").map(&:strip)
      [name, xl_amount(amount).to_i]
    end
  end

  def xs_fund_entry(label, amount, date, cumulative: false)
    type, name = label.split(" · ", 2)
    AccountEntry.create!(entity_id: @fund.entity_id, fund: @fund, reporting_date: date, entry_type: type, name:,
                         amount_cents: xl_amount(amount) * 100, cumulative:)
  end
end
World(IntegrationsXeroStatementsSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("the statements rules for Xero are set up") do
  step 'Alpha AIF I has a ledger account "Xero clearing" of type "liability"'
  { "Capital · Contributions" => "Unit capital contributed", "Bank · HDFC" => "HDFC Current A/c 0123", "Xero · Clearing" => "Xero clearing" }.each do |label, account|
    type, name = label.split(" · ", 2)
    FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type: type, name:, account: fl_account(account))
  end
end

Given("Alpha AIF I has no financial statements settings") do
  FinancialStatementSetting.where(fund_id: @fund.id).delete_all
end

Given("Xero account {string} maps {string} to the rule {string}") do |code, direction, label|
  xl_row(code).set_rule!(xs_rule(label).id, IntegrationAccountMapping::DIRECTIONS.key(direction))
end

Given("Xero account {string} is set to Not mapped") do |code|
  xl_row(code).set!("unmapped")
end

Given("the balancing rule is {string} and Xero {string}") do |label, code|
  xl_conn.update!(settings: xl_conn.settings_hash.merge("clearing_rule_id" => label.present? ? xs_rule(label).id : nil, "xero_clearing_code" => code))
end

Given("the standard statements mapping") do
  step 'the balancing rule is "Xero · Clearing" and Xero "899"'
  step 'Xero account "404" maps "From Xero" to the rule "Non Deal Expense · Audit Fees"'
  step 'Xero account "270" maps "From Xero" to the rule "Interest · (any name)"'
end

Given("someone in CapHive enters {string} of {string} last month") do |label, amount|
  @xs_manual = xs_fund_entry(label, amount, xl_month + 14)
end

Given("a running total {string} of {string} at the end of {int} month(s) ago") do |label, amount, ago|
  xs_fund_entry(label, amount, xl_month(ago).end_of_month, cumulative: true)
end

Given("the statements for last month are locked") do
  FinancialStatement.create!(fund: @fund, entity_id: @fund.entity_id, start_date: xl_month, end_date: xl_month.end_of_month, status: "locked",
                             locked_at: Time.current, locked_by: @meera)
end

Given("the rule {string} is removed") do |label|
  xs_rule(label).destroy!
end

Given("Alpha AIF II keeps statements without the ledger with the rule {string} and a simulated Xero") do |label|
  fund = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha AIF II", currency: "INR")
  FinancialStatementSetup.ensure!(fund)
  account = FinancialStatementAccount.create!(fund:, entity_id: fund.entity_id, name: "Professional fees", account_type: "expense")
  FinancialStatementSetup.new(fund).place_account(account)
  type, name = label.split(" · ", 2)
  FinancialStatementMappingRule.create!(fund:, entity_id: fund.entity_id, entry_type: type, name:, account:)
  @fund_two = fund
  @xl_two = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @meera).connect("xero_ledger", fund.entity_id, owner_id: fund.id).connection
  IntegrationPassJob.perform_now(@xl_two.id, "manual", @meera.id)
end

Given("Alpha AIF III keeps its ledger on with a simulated Xero") do
  fund = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha AIF III", currency: "INR")
  FinancialStatementSetup.ensure!(fund)
  account = FinancialStatementAccount.create!(fund:, entity_id: fund.entity_id, name: "Professional fees", account_type: "expense")
  FinancialStatementSetup.new(fund).place_account(account)
  fl_setting(fund).update!(go_live_date: Date.new(2026, 4, 1), enabled: true)
  # The simulated sign-in offers a firm two organisations (both taken by AIF I and II), so this ledger-mode
  # connection is a plain row: only the copy list reads it
  @xl_three = IntegrationConnection.create!(entity: fund.entity, owner: fund, provider: "xero_ledger", name: "Xero · Alpha AIF III (simulated)",
                                            status: "connected", external_account_id: "aif-three", external_account_name: "Alpha AIF III org",
                                            credentials: {}.to_json, settings: { "simulated" => true }, connected_by: @meera, connected_at: Time.current)
  IntegrationAccountMapping.create!(entity_id: fund.entity_id, integration_connection: @xl_three, external_id: "acct-404", code: "404",
                                    name: "Audit fees", account_type: "EXPENSE", status: "unmapped").set_ledger!(account.id, "in")
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

When("I open the Statements tab") do
  visit financial_statements_path(fund_id: @fund.id)
end

When("I connect a simulated Xero from the Statements tab") do
  visit financial_statements_path(fund_id: @fund.id)
  click_button "fs_xero_simulate"
  click_button "simulated_consent_allow"
  @xl_connection = IntegrationConnection.where(provider: "xero_ledger", owner: @fund).last
  @connection = @xl_connection
end

When("I choose the balancing rule {string} and Xero {string} on the Mapping tab") do |rule, label|
  visit integration_connection_account_mappings_path(xl_conn)
  select rule, from: "integration_statements_clearing_rule"
  select label, from: "integration_ledger_xero_clearing"
  click_button "integration_ledger_clearing_save"
end

When("I post a mapping of {string} to Beta's rule directly") do |code|
  beta_fund = Fund.find_by!(name: "Beta Fund")
  account = FinancialStatementAccount.create!(fund: beta_fund, entity_id: beta_fund.entity_id, name: "Beta expenses", account_type: "expense")
  @beta_rule = FinancialStatementMappingRule.create!(fund: beta_fund, entity_id: beta_fund.entity_id, entry_type: "Expense", name: "Audit", account:)
  page.driver.submit :patch, integration_connection_account_mapping_path(xl_conn, xl_row(code)), target: "in:#{@beta_rule.id}"
end

When("I post a mapping of {string} to the rule {string} directly") do |code, label|
  page.driver.submit :patch, integration_connection_account_mapping_path(xl_conn, xl_row(code)), target: "in:#{xs_rule(label).id}"
end

When("I post Beta's rule as the balancing rule directly") do
  beta_fund = Fund.find_by!(name: "Beta Fund")
  account = FinancialStatementAccount.create!(fund: beta_fund, entity_id: beta_fund.entity_id, name: "Beta clearing", account_type: "liability")
  rule = FinancialStatementMappingRule.create!(fund: beta_fund, entity_id: beta_fund.entity_id, entry_type: "Clearing", name: "Beta", account:)
  page.driver.submit :post, clearing_integration_connection_account_mappings_path(xl_conn), clearing_rule_id: rule.id, xero_clearing_code: "899"
end

When("I copy the mapping of Alpha AIF I on Alpha AIF II's Mapping tab, statements") do
  visit integration_connection_account_mappings_path(@xl_two)
  @xs_copy_options = all("#integration_mapping_copy_source option").map(&:text)
  select xl_conn.name, from: "integration_mapping_copy_source"
  click_button "integration_mapping_copy"
end

When("Meera reconnects the Xero") do
  conn = xl_conn
  provider = conn.connector
  grant = IntegrationProvider::Grant.new(credentials: JSON.parse(conn.credentials), expires_at: conn.token_expires_at, external_account_id: nil,
                                         external_account_name: nil, name: nil, settings: { "simulated" => conn.simulated? })
  tenant = { "tenant_id" => conn.external_account_id, "name" => conn.external_account_name, "id" => conn.settings_hash["xero_connection_id"] }
  conn.reconnect!(provider.grant_for(grant, tenant, conn.owner), @meera)
end

When("Meera disconnects the Xero") do
  xl_conn.disconnect!(@meera)
end

When("the ledger is switched off") do
  fl_setting.update!(enabled: false)
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("the Statements tab shows the Xero card in {string}") do |text|
  visit financial_statements_path(fund_id: @fund.id)
  expect(page).to have_css("#fs_xero_card", text:)
end

Then("there is no Xero card on the Statements tab") do
  visit financial_statements_path(fund_id: @fund.id)
  expect(page).to have_no_css("#fs_xero_card")
end

Then("the Xero connection is in {word} mode") do |mode|
  expect(XeroLedgerProvider.statements_books?(xl_conn)).to eq(mode == "statements")
  expect(xl_conn.settings_hash.key?("books")).to be(false) if mode == "ledger"
end

Then("the Mapping tab says {string} and lists {int} Xero accounts Not mapped") do |text, count|
  visit integration_connection_account_mappings_path(xl_conn)
  expect(page).to have_css("#integration_books_mode", text:)
  expect(page).to have_css("#integration_mapping tbody tr", count:)
end

Then("the balancing rule is saved as {string} and Xero {string}") do |label, code|
  expect(xl_conn.settings_hash.values_at("clearing_rule_id", "xero_clearing_code")).to eq([xs_rule(label).id, code])
end

Then("Xero account {string} is mapped {string} to the rule {string}") do |code, direction, label|
  row = xl_row(code)
  expect([row.status, IntegrationAccountMapping::DIRECTIONS[row.direction], row.target_type, row.target_id])
    .to eq(["mapped", direction, "FinancialStatementMappingRule", xs_rule(label).id])
end

Then("Alpha AIF II's Xero account {string} is mapped {string} to its rule {string}") do |code, direction, label|
  row = IntegrationAccountMapping.find_by!(integration_connection_id: @xl_two.id, code:)
  expect([row.status, IntegrationAccountMapping::DIRECTIONS[row.direction], row.target_id]).to eq(["mapped", direction, xs_rule(label, fund: @fund_two).id])
end

Then("the copy list doesn't offer Alpha AIF III's ledger connection") do
  expect(@xs_copy_options).to include(xl_conn.name)
  expect(@xs_copy_options).not_to include(@xl_three.name)
end

Then("the balancing rule is still not chosen") do
  expect(xl_conn.settings_hash["clearing_rule_id"]).to be_nil
end

Then("last month has the Xero entries {string}") do |text|
  expect(xs_entries).to eq(xs_pairs(text))
  xs_entry_records.each do |entry|
    expect([entry.reporting_date, entry.cumulative, entry.capital_commitment_id]).to eq([xl_month.end_of_month, false, nil])
    expect(entry.notes).to start_with("From Xero · #{I18n.l(xl_month, format: '%b %Y')}")
  end
end

Then("last month has no Xero entries") do
  expect(xs_entries).to eq({})
end

Then("the month before last has Xero entries") do
  expect(xs_entries(xl_month(2))).not_to be_empty
end

Then("the Xero entries keep their ids") do
  expect(xs_entry_records.map(&:id)).to eq(@xs_ids)
end

Given("the Xero entry ids are noted") do
  @xs_ids = xs_entry_records.map(&:id)
end

Then("no Xero entry was soft-deleted") do
  ids = IntegrationRecordLink.where(integration_connection_id: xl_conn.id, local_type: "AccountEntry").pluck(:local_id)
  expect(AccountEntry.only_deleted.where(id: ids)).to be_none
end

Then("the statements for last month show {string}") do |text|
  result = FinancialStatementCalculator.call(fund: @fund, start_date: xl_month, end_date: xl_month.end_of_month)
  xs_pairs(text).each do |account, rupees|
    expect((result.figures.dig(fl_account(account).id, "period").to_d / 100).to_i).to eq(rupees), account
  end
  @xs_checks = result.checks
end

Then("the statements' Balance check passed") do
  expect(@xs_checks.find { |c| c["key"] == "balance" }["status"]).to eq("passed")
end

Then("the entry someone entered is unchanged") do
  entry = AccountEntry.with_deleted.where(id: @xs_manual.id).first!
  expect([entry.deleted_at, entry.amount_cents.to_d]).to eq([nil, @xs_manual.amount_cents.to_d])
end

Then("the Statements card says {string}") do |text|
  visit financial_statements_path(fund_id: @fund.id)
  expect(page).to have_css("#fs_xero_mode", text:)
end

Then("the Mapping tab warns that the ledger is on") do
  visit integration_connection_account_mappings_path(xl_conn)
  expect(page).to have_css("#integration_books_mismatch", text: "ledger is on now")
end

Then("the Ledger card warns that the connection must be made again") do
  visit fund_ledger_setting_path(fund_id: @fund.id)
  expect(page).to have_css("#fl_xero_books_mismatch", text: "connect Xero again from the Ledger tab")
end

Then("the Mapping tab offers ledger accounts") do
  visit integration_connection_account_mappings_path(xl_conn)
  expect(page).to have_css("#integration_ledger_clearing_account")
  expect(page).to have_no_css("#integration_books_mode")
end

Then("a Xero sync reads no month") do
  step "the Xero sync runs"
  run = xl_conn.integration_sync_runs.where(kind: "pass").order(:id).last
  expect(xl_conn.connector.months_for(xl_conn)).to eq([])
  expect(run.written_count.to_i).to eq(0)
end

Then("the Reconcile tab says {string} with a {string} column") do |mode, column|
  expect(page).to have_css("#integration_reconcile_mode", text: mode)
  expect(page).to have_css("#integration_reconcile thead th", text: column)
end
