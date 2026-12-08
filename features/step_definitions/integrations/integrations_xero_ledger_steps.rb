# frozen_string_literal: true

# Xero · fund books (openspec/changes/xero-fund-ledger-sync/business-rules.md). Reused: fund_ledger_steps.rb
# (Alpha AIF I set up for the ledger, Meera / Ravi / Kiran, fl_account, fl_journal), integrations_steps.rb,
# integrations_events_steps.rb (Activity entries), integrations_simulator_console_steps.rb (faults).

module IntegrationsXeroLedgerSteps
  def xl_conn = (@xl_connection || raise("no Xero ledger connection")).reload

  def xl_row(code)
    IntegrationAccountMapping.find_by!(integration_connection_id: xl_conn.id, code:)
  end

  def xl_store(type) = xl_conn.integration_simulated_records.live.of_type(type)

  def xl_month(ago = 1) = (Time.zone.today << ago).beginning_of_month

  def xl_journals(month = xl_month)
    FundLedgerJournal.where(fund_id: @fund.id).where("import_ref LIKE ?", "#{XeroLedgerInbound.ref(xl_conn, month)}%").order(:id)
  end

  def xl_lines(journal)
    journal.reload.lines.to_h { |l| [FinancialStatementAccount.find(l.financial_statement_account_id).name, (l.amount_cents.to_d / 100).to_i] }
  end

  def xl_amount(text) = text.delete(",").to_d
end
World(IntegrationsXeroLedgerSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("Alpha AIF I has a ledger account {string} of type {string}") do |name, type|
  account = FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name:, account_type: type)
  FinancialStatementSetup.new(@fund).place_account(account)
end

Given("Alpha AIF I has a simulated Xero for its books") do
  @xl_connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @meera).connect("xero_ledger", @fund.entity_id, owner_id: @fund.id).connection
  @connection = @xl_connection
  IntegrationPassJob.perform_now(@xl_connection.id, "manual", @meera.id)
end

Given("the Xero books are mapped: {string} From Xero to {string}, {string} From Xero to {string}") do |c1, a1, c2, a2|
  xl_row(c1).set_ledger!(fl_account(a1).id, "in")
  xl_row(c2).set_ledger!(fl_account(a2).id, "in")
end

Given("Xero account {string} goes To Xero from {string}") do |code, account|
  xl_row(code).set_ledger!(fl_account(account).id, "out")
end

Given("the clearing accounts are {string} and Xero {string}") do |account, code|
  xl_conn.update!(settings: xl_conn.settings_hash.merge("clearing_account_id" => fl_account(account).id, "xero_clearing_code" => code))
end

Given("Xero account {string} has {string} last month") do |code, amount|
  record = xl_store("MonthlyAmount").find { |r| r.fields["AccountCode"] == code && r.fields["Month"] == xl_month.strftime("%Y-%m") }
  attrs = { "AccountCode" => code, "Month" => xl_month.strftime("%Y-%m"), "Amount" => xl_amount(amount).to_s }
  record ? record.update!(fields: attrs) : IntegrationSimulatedRecord.write!(xl_conn, "MonthlyAmount", attrs, origin: "console")
end

Given("Xero has amounts for {string} before the ledger go-live") do |code|
  month = Date.new(2026, 3, 1)
  IntegrationSimulatedRecord.write!(xl_conn, "MonthlyAmount", { "AccountCode" => code, "Month" => month.strftime("%Y-%m"), "Amount" => "99999" }, origin: "console")
end

Given("Xero's period lock date is the end of last month") do
  org = xl_store("Organisation").first
  org.update!(fields: org.fields.merge("PeriodLockDate" => xl_month.end_of_month.iso8601))
end

Given("an approved journal last month moves {string} into {string} and {string}") do |amount, first, second|
  rupees = xl_amount(amount)
  journal = FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)
  ApprovalMakerCache.reset
  saved = FundLedgerJournalAction.save(journal, { kind: "adjustment", journal_date: xl_month + 9, description: "Capital #{amount}",
                                                  lines_attributes: { "0" => { financial_statement_account_id: fl_account(first).id, amount_cents: rupees * 100 },
                                                                      "1" => { financial_statement_account_id: fl_account(second).id, amount_cents: rupees * 100 } } },
                                       user: @meera)
  expect(saved.ok?).to be(true), saved.error
  FundLedgerJournalAction.submit(journal, user: @meera, notify: false)
  ApprovalMakerCache.reset
  expect(FundLedgerJournalAction.approve(journal.reload, user: @ravi).ok?).to be(true)
end

Given("a submitted journal last month moves {string} into {string} and {string}") do |amount, first, second|
  rupees = xl_amount(amount)
  journal = FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)
  ApprovalMakerCache.reset
  FundLedgerJournalAction.save(journal, { kind: "adjustment", journal_date: xl_month + 12, description: "Waiting #{amount}",
                                          lines_attributes: { "0" => { financial_statement_account_id: fl_account(first).id, amount_cents: rupees * 100 },
                                                              "1" => { financial_statement_account_id: fl_account(second).id, amount_cents: rupees * 100 } } },
                               user: @meera)
  FundLedgerJournalAction.submit(journal, user: @meera, notify: false)
end

Given("the Xero journal for last month is approved by Ravi") do
  ApprovalMakerCache.reset
  result = FundLedgerJournalAction.approve(xl_journals.first, user: @ravi)
  expect(result.ok?).to be(true), result.error
end

# ── Actions ───────────────────────────────────────────────────────────────────────────────────────

# fund-ledger-simplify: the Xero card moved from the old Ledger tab to ⚙ Setup
When("I connect a simulated Xero from Setup") do
  visit setup_home_financial_statements_path(fund_id: @fund.id)
  click_button "fl_xero_simulate"
  click_button "simulated_consent_allow"
  @xl_connection = IntegrationConnection.where(provider: "xero_ledger", owner: @fund).last
  @connection = @xl_connection
end

When("the Xero sync runs") do
  IntegrationPassJob.perform_now(xl_conn.id, "manual", @meera.id)
end

When("the Xero sync runs again") do
  step "the Xero sync runs"
end

When("I set Xero account {string} to {string} on the Mapping tab") do |code, choice|
  visit integration_connection_account_mappings_path(xl_conn)
  row = xl_row(code)
  value = find("#integration_account_target_#{row.id}").find("option", text: choice, exact_text: true).value
  page.driver.submit :patch, integration_connection_account_mapping_path(xl_conn, row), target: value
end

When("I choose the clearing accounts {string} and Xero {string} on the Mapping tab") do |account, label|
  visit integration_connection_account_mappings_path(xl_conn)
  select account, from: "integration_ledger_clearing_account", match: :prefer_exact
  select label, from: "integration_ledger_xero_clearing"
  click_button "integration_ledger_clearing_save"
end

When("I open the Reconcile tab") do
  visit reconcile_integration_connection_path(xl_conn)
end

When("I post a mapping of {string} to Beta's account directly") do |code|
  beta_fund = Fund.find_by!(name: "Beta Fund")
  beta_account = FinancialStatementAccount.create!(fund: beta_fund, entity_id: beta_fund.entity_id, name: "Beta expenses", account_type: "expense")
  page.driver.submit :patch, integration_connection_account_mapping_path(xl_conn, xl_row(code)), target: "in:#{beta_account.id}"
end

When("CapHive support signed in as me connects Xero for Alpha AIF I") do
  @support_session = impersonation_session_for(@meera)
  @support_session.post "/integrations/xero_ledger/connect?owner_id=#{@fund.id}"
  @support_session.follow_redirect! while @support_session.response.redirect?
end

When("I post a simulated Xero connect for Alpha AIF I directly") do
  rack_browser.post "/integrations/xero_ledger/connect?owner_id=#{@fund.id}&simulated=1"
  @last_status = rack_browser.last_response.status
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("Alpha AIF I has a Xero connection {string} owned by the fund") do |name|
  expect(xl_conn.name).to eq(name)
  expect([xl_conn.owner_type, xl_conn.owner_id, xl_conn.simulated?]).to eq(["Fund", @fund.id, true])
end

Then("the Mapping tab lists {int} Xero accounts Not mapped") do |count|
  visit integration_connection_account_mappings_path(xl_conn)
  expect(page).to have_css("#integration_mapping tbody tr", count:)
  expect(IntegrationAccountMapping.where(integration_connection_id: xl_conn.id, status: "unmapped").count).to eq(count)
end

Then("Xero account {string} is mapped {string} to {string}") do |code, direction, account|
  row = xl_row(code)
  expect([row.status, IntegrationAccountMapping::DIRECTIONS[row.direction], row.target_id]).to eq(["mapped", direction, fl_account(account).id])
end

Then("Xero account {string} is Not mapped") do |code|
  expect(xl_row(code).status).to eq("unmapped")
end

Then("the clearing accounts are saved as {string} and {string}") do |account, code|
  expect(xl_conn.settings_hash.values_at("clearing_account_id", "xero_clearing_code")).to eq([fl_account(account).id, code])
end

Then("the Mapping tab says {string}") do |text|
  expect(page).to have_text(text)
end

Then("the mapping answer says {string}") do |text|
  expect(page.html).to include(CGI.escapeHTML(text))
end

Then("there is no Xero card on Setup") do
  visit setup_home_financial_statements_path(fund_id: @fund.id)
  expect(page).to have_no_css("#fl_xero_card")
end

Then("the request is refused and no Xero connection is made") do
  expect(@last_status).to be_in([302, 303, 404])
  expect(IntegrationConnection.where(provider: "xero_ledger")).to be_none
end

Then("last month's Xero journal waits for approval with lines {string}") do |lines|
  journal = xl_journals.first
  expect(journal.status).to eq("submitted")
  expect(journal.description).to eq("Xero · #{I18n.l(xl_month, format: '%b %Y')}")
  expected = lines.split(/,\s+/).to_h do |pair|
    name, amount = pair.split("=").map(&:strip)
    [name, xl_amount(amount).to_i]
  end
  expect(xl_lines(journal)).to eq(expected)
end

Then("there is {int} Xero journal(s) for last month") do |count|
  expect(xl_journals.count).to eq(count)
end

Then("Meera can't approve it and Ravi can") do
  journal = xl_journals.first
  ApprovalMakerCache.reset
  expect(FundLedgerJournalAction.approve(journal, user: @meera).error).to eq("You prepared this journal, so someone else must approve it")
  ApprovalMakerCache.reset
  expect(FundLedgerJournalAction.approve(journal.reload, user: @ravi).ok?).to be(true)
end

Then("a correction journal {string} waits with lines {string}") do |suffix, lines|
  correction = xl_journals.find_by!(import_ref: "#{XeroLedgerInbound.ref(xl_conn, xl_month)}-#{suffix}")
  expect(correction.status).to eq("submitted")
  expected = lines.split(/,\s+/).to_h do |pair|
    name, amount = pair.split("=").map(&:strip)
    [name, xl_amount(amount).to_i]
  end
  expect(xl_lines(correction)).to eq(expected)
end

Then("no Xero journal is dated before the ledger go-live") do
  refs = FundLedgerJournal.where(fund_id: @fund.id).where("import_ref LIKE ?", "XERO-%").pluck(:journal_date)
  expect(refs).not_to be_empty
  expect(refs.min).to be >= Date.new(2026, 4, 1)
end

Then("no Xero journal line is on {string}") do |account|
  ids = FundLedgerJournal.where(fund_id: @fund.id).where("import_ref LIKE ?", "XERO-%").pluck(:id)
  expect(FundLedgerJournalLine.where(fund_ledger_journal_id: ids, financial_statement_account_id: fl_account(account).id)).to be_none
end

Then("Xero has {int} manual journal(s)") do |count|
  expect(xl_store("ManualJournal").count).to eq(count)
end

Then("Xero's manual journal {int} for last month is {string} with lines {string}") do |n, narration_end, lines|
  journal = xl_store("ManualJournal").order(:id).select { |r| r.fields["Date"] == xl_month.end_of_month.iso8601 }[n - 1]
  expect(journal).to be_present
  expect(journal.fields["Status"]).to eq("POSTED")
  expect(journal.fields["Narration"]).to end_with(narration_end)
  expected = lines.split(/,\s+/).to_h do |pair|
    code, amount = pair.split("=").map(&:strip)
    [code, xl_amount(amount)]
  end
  expect(journal.fields["JournalLines"].to_h { |l| [l["AccountCode"], BigDecimal(l["LineAmount"].to_s)] }).to eq(expected)
end

Then("no manual journal line is on Xero account {string}") do |code|
  lines = xl_store("ManualJournal").flat_map { |r| r.fields["JournalLines"] }
  expect(lines.map { |l| l["AccountCode"] }).not_to include(code)
end

Then("the newest Xero sync is {string} with detail containing {string}") do |result, text|
  run = xl_conn.integration_sync_runs.where(kind: "pass").order(:id).last
  expect(run.display_status).to eq(result)
  expect(run.error_message).to include(text)
end

Then("the Xero connection is {string}") do |status|
  expect(xl_conn.status).to eq(status)
end

Then("every reconcile row shows no difference") do
  expect(page).to have_css("#integration_reconcile tbody tr")
  expect(page).to have_no_css("#integration_reconcile tr.table-warning")
  expect(page).to have_text("Both sides agree")
end

Then("the Reconcile tab shows {int} difference(s)") do |count|
  expect(page).to have_css("#integration_reconcile tr.table-warning", count:)
end

Then("the newest Xero sync wrote {int}") do |count|
  run = xl_conn.integration_sync_runs.where(kind: "pass").order(:id).last
  expect([run.display_status, run.written_count]).to eq(["Completed", count])
end

Given("all the Xero journals are approved by Ravi") do
  FundLedgerJournal.where(fund_id: @fund.id, status: "submitted").where("import_ref LIKE ?", "XERO-%").find_each do |journal|
    ApprovalMakerCache.reset
    result = FundLedgerJournalAction.approve(journal, user: @ravi)
    expect(result.ok?).to be(true), result.error
  end
end
