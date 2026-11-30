# Step definitions for features/funds/fund_ledger/*.feature and features/security/fund_ledger_security.feature —
# the optional derived fund ledger. Every scenario names its H/E/X ID; the rows are in
# openspec/changes/fund-ledger-derived/business-rules.md (shared setup: Alpha AIF I, Golden Capital, ₹ lakh).
#
# Amounts in steps are in ₹ lakh ("4.72", "-120"); the models store cents (1 lakh = 1,00,000 rupees = 1,00,00,000 cents).

module FundLedgerWorld
  def fl_cents(lakh)
    (lakh.to_s.delete(",").to_d * 100_000 * 100).round(2)
  end

  def fl_lakh(cents)
    (cents.to_d / 100 / 100_000).round(2)
  end

  def fl_account(name, fund: @fund)
    FinancialStatementAccount.find_by!(fund_id: fund.id, name:)
  end

  def fl_user(name)
    { "Meera" => @meera, "Ravi" => @ravi, "Kiran" => @kiran, "Priya" => @priya, "Omar" => @omar }.fetch(name)
  end

  # "Alpha AIF I" is the shared fund; others are made by the chart steps
  def fl_named_fund(name)
    return @fund if name == @fund.name

    (@fl_funds ||= {})[name] ||= Fund.find_by!(entity_id: @fund.entity_id, name:)
  end

  def fl_setting(fund = @fund)
    FundLedgerSetting.find_or_create_by!(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
  end

  def fl_make_user(name, roles:, tags: nil, entity: @fund.entity)
    user = FactoryBot.create(:user, entity:, first_name: name, last_name: "Golden", tag_list: tags)
    roles.each { |r| user.add_role r }
    user
  end

  # Journal with lines given as [[account name, lakh], …]; saved through the action so the preparer log is written
  # Each step that changes a journal is its own "request": the preparer memo is per request / job, and Cucumber
  # steps run outside one, so it is reset here as the maker–checker steps do (an id reused across scenarios in
  # one worker would otherwise look already recorded)
  def fl_request
    ApprovalMakerCache.reset
    yield
  end

  def fl_journal(lines, kind: "payment", date: "2026-06-10", description: "Journal", by: @meera)
    ApprovalMakerCache.reset
    journal = FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id)
    attrs = { kind:, journal_date: Date.parse(date), description:,
              lines_attributes: lines.each_with_index.to_h { |(name, lakh), i| [i.to_s, { financial_statement_account_id: fl_account(name).id, amount_cents: fl_cents(lakh) }] } }
    @fl_result = FundLedgerJournalAction.save(journal, attrs, user: by)
    journal
  end

  def fl_ledger_bells(name)
    Noticed::Notification.where(recipient: fl_user(name)).includes(:event).map(&:event)
                         .grep(FundLedgerNotifier).map { |e| e.params.to_h.with_indifferent_access[:message] }
  end

  def fl_switch(on:, by: @meera)
    @fl_switch = FundLedgerSwitch.call(fund: @fund, user: by, on:)
  end
end
World(FundLedgerWorld)

### Shared setup ###############################################################

# business-rules.md#shared-setup: Golden Capital (Fund ledger on), Meera / Ravi / Kiran / Priya, Alpha AIF I (INR,
# financial year April) with its statement accounts, system accounts, settles-against rules and mapping rules
Given('Alpha AIF I is set up for the ledger') do
  steps %(
    Given there is a user "first_name=Meera;last_name=Golden" for an entity "name=Golden Capital;entity_type=Investment Fund;currency=INR"
    Given the user has role "company_admin"
    Given there is a fund "name=Alpha AIF I;currency=INR;unit_types=A1" for the entity
  )
  @meera = @user
  @fund.entity.permissions.set(:enable_fund_ledger)
  @fund.entity.save!
  @ravi = fl_make_user("Ravi", roles: %i[company_admin approver], tags: "FundAccounting")
  @kiran = fl_make_user("Kiran", roles: %i[company_admin approver])
  FinancialStatementSetup.ensure!(@fund)
  @fund.financial_statement_setting.update!(fiscal_year_start_month: 4)
  setup = FinancialStatementSetup.new(@fund)
  accounts = {
    "HDFC Current A/c 0123" => "asset", "Drawdown receivable" => "asset", "Investments – cost" => "asset", "Fair value adjustment" => "asset",
    "Payables" => "liability", "Management fee payable" => "liability", "TDS payable u/s 194LBB" => "liability",
    "Unit capital contributed" => "capital", "Distributions to unitholders" => "capital", "Accumulated P&L" => "capital",
    "Professional fees" => "expense", "Bank and custody charges" => "expense", "Management fee" => "expense",
    "Interest income" => "income", "Realised gain on investments" => "gain_loss", "Change in unrealised gain" => "gain_loss"
  }
  accounts.each do |name, type|
    account = FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name:, account_type: type)
    setup.place_account(account)
  end
  {
    "Professional fees" => "HDFC Current A/c 0123", "Bank and custody charges" => "HDFC Current A/c 0123",
    "Management fee" => "Management fee payable", "Interest income" => "HDFC Current A/c 0123"
  }.each do |name, target|
    FundLedgerAccountSetting.create!(fund: @fund, entity_id: @fund.entity_id, account: fl_account(name), settles_against: fl_account(target))
  end
  [["Non Deal Expense", "Audit Fees", "Professional fees"], ["Non Deal Expense", "Bank Charges", "Bank and custody charges"],
   ["Fees", "", "Management fee"], ["Interest", "", "Interest income"]].each do |type, name, account|
    FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type: type, name:, account: fl_account(account))
  end
  FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type: "Portfolio Allocation", name: "", excluded: true)
  fl_setting.update!(go_live_date: Date.new(2026, 4, 1))
end

# Every system account set as in the shared setup (Bank → HDFC Current A/c 0123, …)
Given('the ledger system accounts are set') do
  {
    "bank" => "HDFC Current A/c 0123", "drawdown_receivable" => "Drawdown receivable", "investments_cost" => "Investments – cost",
    "fv_adjustment" => "Fair value adjustment", "contributions" => "Unit capital contributed", "distributions" => "Distributions to unitholders",
    "realised_gain" => "Realised gain on investments", "unrealised_gain" => "Change in unrealised gain",
    "tds_payable" => "TDS payable u/s 194LBB", "fee_payable" => "Management fee payable"
  }.each do |kind, name|
    FundLedgerSystemAccount.create!(fund: @fund, entity_id: @fund.entity_id, kind:, account: fl_account(name))
  end
end

Given('the ledger system accounts are set except {string}') do |label|
  step "the ledger system accounts are set"
  FundLedgerSystemAccount.where(fund_id: @fund.id, kind: FundLedgerSystemAccount::KINDS.find { |_, v| v[1] == label }&.first).delete_all
end

# The approved opening balance journal #12 at 31 Mar 2026 (shared setup)
Given('the opening balance is approved') do
  journal = fl_journal([["HDFC Current A/c 0123", "50"], ["Investments – cost", "400"], ["Fair value adjustment", "30"],
                        ["Payables", "5"], ["Unit capital contributed", "450"], ["Accumulated P&L", "25"]],
                       kind: "opening", date: "2026-03-31", description: "Audited Balance Sheet at 31 Mar 2026")
  expect(@fl_result.ok?).to be(true), @fl_result.error
  journal.update_columns(status: "approved", approved_by_id: @ravi.id, approved_at: Time.current)
  @fl_opening = journal
end

Given('the opening balance is entered but not approved') do
  fl_journal([["HDFC Current A/c 0123", "50"], ["Unit capital contributed", "50"]], kind: "opening", date: "2026-03-31", description: "Opening")
end

Given('the ledger is on') do
  fl_setting.update!(enabled: true)
end

Given('the entity does not offer the fund ledger') do
  @fund.entity.permissions.unset(:enable_fund_ledger)
  @fund.entity.save!
end

Given('the fund ledger permission is off for Golden Capital') do
  step "the entity does not offer the fund ledger"
end

Given('Priya has read-only access to Alpha AIF I') do
  @priya = fl_make_user("Priya", roles: %i[employee])
  access = AccessRight.new(entity_id: @fund.entity_id, owner: @fund, user_id: @priya.id)
  access.permissions.set(:read)
  access.save!
end

Given('Omar is an admin of Silver Partners with fund Silver Fund I') do
  other = FactoryBot.create(:entity, name: "Silver Partners", entity_type: "Investment Fund")
  other.permissions.set(:enable_fund_ledger)
  other.save!
  @omar = FactoryBot.create(:user, entity: other, first_name: "Omar")
  @omar.add_role :company_admin
  @silver_fund = FactoryBot.create(:fund, entity: other, name: "Silver Fund I", currency: "INR")
  @silver_account = FinancialStatementAccount.create!(fund: @silver_fund, entity_id: other.id, name: "Silver Bank", account_type: "asset")
end

Given('the mapping rule {string} {string} sends entries to {string}') do |entry_type, name, account|
  FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type:, name:, account: fl_account(account))
end

# E7 / E8: whether a distribution since go-live withheld tax (the recipe itself is exercised in phase 2's legs feature)
Given('a distribution since go-live withheld tax') do
  allow_any_instance_of(FundLedgerSwitchCheck).to receive(:taxed_distributions?).and_return(true)
end

Given('the fund has a portfolio investment') do
  @fl_has_holdings = true
  allow(PortfolioInvestment).to receive(:exists?).and_call_original
  allow(PortfolioInvestment).to receive(:exists?).with(fund_id: @fund.id).and_return(true)
end

Given('the statement set {string} to {string} is locked') do |from, to|
  FinancialStatement.create!(fund: @fund, entity_id: @fund.entity_id, start_date: Date.parse(from), end_date: Date.parse(to), status: "locked",
                             locked_at: Time.current, locked_by: @meera)
end

Given('the account {string} of type {string} has no settles-against rule') do |name, type|
  FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name:, account_type: type)
end

Given('Golden Capital\'s fund {string} has a January financial year') do |name|
  @beta = FactoryBot.create(:fund, entity: @fund.entity, name:, currency: "INR")
  FinancialStatementSetup.ensure!(@beta)
  @beta.financial_statement_setting.update!(fiscal_year_start_month: 1)
end

### Actions ####################################################################

When('{word} switches the ledger on') do |name|
  fl_switch(on: true, by: fl_user(name))
end

When('{word} switches the ledger off') do |name|
  fl_switch(on: false, by: fl_user(name))
end

When('Meera sets go-live to {string}') do |date|
  @fl_setting_saved = fl_setting.update(go_live_date: Date.parse(date))
end

When('Meera sets go-live of {string} to {string}') do |fund_name, date|
  fund = Fund.find_by!(name: fund_name)
  setting = FundLedgerSetting.find_or_initialize_by(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
  @fl_setting_saved = setting.update(go_live_date: Date.parse(date))
  @fl_setting_errors = setting.errors.full_messages
end

When('Meera sets the {string} system account to {string}') do |label, account_name|
  kind = FundLedgerSystemAccount::KINDS.find { |_, v| v[1] == label }.first
  @fl_system_account = FundLedgerSystemAccount.find_or_initialize_by(fund_id: @fund.id, kind:) { |r| r.entity_id = @fund.entity_id }
  @fl_system_account.account = fl_account(account_name)
  @fl_system_account_saved = @fl_system_account.save
end

When('Meera sets {string} to settle against {string}') do |account_name, target|
  account = fl_account(account_name)
  setting = account.ledger_setting || account.build_ledger_setting(fund: @fund, entity_id: @fund.entity_id)
  setting.settles_against = fl_account(target)
  @fl_rule_saved = setting.save
  @fl_rule_errors = setting.errors.full_messages
end

### Journals ###################################################################

When('Meera saves a payment journal dated {string} with lines:') do |date, table|
  @fl_journal = fl_journal(table.raw.map { |a, b| [a, b] }, date:, description: "Management fee Q1 paid to manager")
end

When('Meera saves an opening balance dated {string} with lines:') do |date, table|
  @fl_journal = fl_journal(table.raw.map { |a, b| [a, b] }, kind: "opening", date:, description: "Opening balance")
end

When('{word} submits the journal') do |name|
  @fl_result = fl_request { FundLedgerJournalAction.submit(@fl_journal.reload, user: fl_user(name)) }
end

When('{word} approves the journal') do |name|
  @fl_result = fl_request { FundLedgerJournalAction.approve(@fl_journal.reload, user: fl_user(name)) }
end

When('{word} rejects the journal with {string}') do |name, reason|
  @fl_result = fl_request { FundLedgerJournalAction.reject(@fl_journal.reload, user: fl_user(name), reason:) }
end

When('{word} reverses the journal dated {string}') do |name, date|
  @fl_result = fl_request { FundLedgerJournalAction.reverse(@fl_journal.reload, user: fl_user(name), date: Date.parse(date)) }
  @fl_reversal = @fl_result.journal if @fl_result.ok?
end

When('{word} edits a line of the journal to {string} on {string}') do |name, lakh, account_name|
  line = @fl_journal.reload.lines.find { |l| l.account.name == account_name }
  other = @fl_journal.lines.find { |l| l.id != line.id }
  attrs = { lines_attributes: { "0" => { id: line.id, amount_cents: fl_cents(lakh) }, "1" => { id: other.id, amount_cents: fl_cents(lakh) } } }
  @fl_result = fl_request { FundLedgerJournalAction.save(@fl_journal, attrs, user: fl_user(name)) }
end

Then('the journal is saved as a draft') do
  expect(@fl_result.ok?).to be(true), @fl_result.error
  expect(@fl_journal.reload.status).to eq("draft")
end

Then('the journal is refused with {string}') do |message|
  expect(@fl_result.ok?).to be(false)
  expect(@fl_result.error).to include(message)
end

Then('the journal is {string}') do |status|
  expect(@fl_journal.reload.status_label).to eq(status)
end

Then('the journal shows the reason {string}') do |reason|
  expect(@fl_journal.reload.rejection_reason).to eq(reason)
end

Then('the journal was approved by Ravi') do
  expect(@fl_journal.reload.approved_by).to eq(@ravi)
end

Then('{word} is a preparer of the journal') do |name|
  expect(@fl_journal.reload.preparer_ids).to include(fl_user(name).id)
end

Then('the reversal is a draft with lines:') do |table|
  expect(@fl_reversal.status).to eq("draft")
  expect(@fl_reversal.reversal_of).to eq(@fl_journal)
  got = @fl_reversal.lines.includes(:account).map { |l| [l.account.name, fl_lakh(l.amount_cents).to_s("F")] }.sort
  expect(got).to eq(table.raw.map { |a, b| [a, b.to_d.to_s("F")] }.sort)
end

Then('the original journal is unchanged') do
  expect(@fl_journal.reload.status).to eq("approved")
  expect(@fl_journal.lines.all? { |l| l.amount_cents.negative? }).to be(true)
end

### Assertions: setup, switch ##################################################

Then('the ledger is on from {string}') do |date|
  expect(@fl_switch.success?).to be(true), Array(@fl_switch[:blockers]).inspect
  expect(fl_setting.reload.enabled).to be(true)
  expect(fl_setting.go_live_date).to eq(Date.parse(date))
end

Then('the ledger is off') do
  expect(fl_setting.reload.enabled).to be(false)
end

Then('switching on is refused with {string}') do |text|
  expect(@fl_switch.success?).to be(false)
  expect(Array(@fl_switch[:blockers]).join(" | ")).to include(text)
end

Then('switching on is not refused for {string}') do |text|
  expect(Array(@fl_switch[:blockers]).join(" | ")).not_to include(text)
end

Then('the gap list names {string}') do |label|
  expect(FundLedgerSwitchCheck.new(@fund).gaps.pluck(:label)).to include(label)
end

Then('the gap list does not name {string}') do |label|
  expect(FundLedgerSwitchCheck.new(@fund).gaps.pluck(:label)).not_to include(label)
end

Then('the conflict list names {string}') do |rule_label|
  expect(FundLedgerSwitchCheck.new(@fund).conflicts.map { |c| c[:rule].key_label }).to include(rule_label)
end

Then('the conflict list does not name {string}') do |rule_label|
  expect(FundLedgerSwitchCheck.new(@fund).conflicts.map { |c| c[:rule].key_label }).not_to include(rule_label)
end

Then('the conflict for {string} says {string}') do |rule_label, text|
  conflict = FundLedgerSwitchCheck.new(@fund).conflicts.find { |c| c[:rule].key_label == rule_label }
  expect(conflict[:why]).to include(text)
end

Then('go-live is refused with {string}') do |text|
  expect(@fl_setting_saved).to be(false)
  expect((@fl_setting_errors || fl_setting.errors.full_messages).join(" | ")).to include(text)
end

Then('go-live is accepted') do
  expect(@fl_setting_saved).to be(true), @fl_setting_errors.inspect
end

Then('the system account is refused with {string}') do |text|
  expect(@fl_system_account_saved).to be(false)
  expect(@fl_system_account.errors.full_messages.join(" | ")).to include(text)
end

Then('the rule is refused with {string}') do |text|
  expect(@fl_rule_saved).to be(false)
  expect(@fl_rule_errors.join(" | ")).to include(text)
end

Then('{word} has {int} fund ledger notification(s)') do |name, count|
  expect(fl_ledger_bells(name).size).to eq(count)
end

Then('{word}\'s fund ledger notification says {string}') do |name, text|
  expect(fl_ledger_bells(name).join(" | ")).to include(text)
end

### UI ##########################################################################

Given('I am logged in as {word} for the ledger') do |name|
  @user = fl_user(name)
  steps %(
    And I am signed in as the current user
  )
end

# fund-ledger-simplify: the old Ledger tab's address is now Close the period, which opens ⚙ Setup while the ledger is
# off (and is refused without the permission)
When('I open the Close the period tab') do
  visit fund_ledger_setting_path(fund_id: @fund.id)
end

# ⚙ Setup: the ledger's status, Switch on / off, system accounts, conflicts and every setting
When('I open the ledger Setup') do
  visit setup_home_financial_statements_path(fund_id: @fund.id)
  expect(page).to have_css("#fs_setup_intro")
end

Then('I see the ledger status says {string}') do |text|
  expect(page).to have_css("#fl_status", text:)
end

Then('Setup does not offer the ledger') do
  expect(page).to have_css("#fs_setup_list")
  expect(page).to have_no_css("#fl_status")
end

# The header badge every Financial Statements page shows while the ledger is on
Then('the header says the ledger is on from {string}') do |date|
  expect(page).to have_css("#fs_ledger_state", text: "on from #{date}")
end

# The tab bar, left to right, without the waiting-journal counts (e.g. "Close the period · Statements · Journal vouchers · Accounts")
Then('the Financial Statements tabs are {string}') do |labels|
  expect(page).to have_css("#fs_tabs")
  shown = all("#fs_tabs .nav-link").map { |link| link.text.gsub(/\s+\d+\z/, "").strip }
  expect(shown.join(" · ")).to eq(labels)
end

When('I open the Financial Statements Accounts tab') do
  visit financial_statement_mappings_path(fund_id: @fund.id)
  expect(page).to have_css("#fs_tabs")
end

# H38 / E92: the Accounts tab's pointer to How CapHive records events, at the top of the tab (only while the ledger is on)
Then('the top of the Accounts tab says {string}') do |text|
  expect(page).to have_css("#fs_mapping_posting_note", text:)
  # Above the toolbar (the figures period and checks): the note comes first in the document
  following = page.evaluate_script(
    "document.getElementById('fs_mapping_posting_note').compareDocumentPosition(document.getElementById('fs_accounts_toolbar')) & Node.DOCUMENT_POSITION_FOLLOWING"
  )
  expect(following).to be_positive
end

When('I click How CapHive records events on the Accounts tab') do
  find("#fs_mapping_posting_rules").click
end

Then('I see How CapHive records events') do
  expect(page).to have_current_path(events_fund_ledger_setting_path(fund_id: @fund.id))
  expect(page).to have_css("#fl_events")
  expect(page).to have_css("#fs_pill_events.active")
end

Then('the Accounts tab has no posting rules note') do
  expect(page).to have_css("#fs_accounts")
  expect(page).to have_no_css("#fs_mapping_posting_note")
end

When('I set the {string} system account to {string} on Setup') do |label, account_name|
  kind = FundLedgerSystemAccount::KINDS.find { |_, v| v[1] == label }.first
  within("#fl_system_account_#{kind}") { click_on(FundLedgerSystemAccount.exists?(fund_id: @fund.id, kind:) ? "Change" : "Set") }
  select account_name, from: "fund_ledger_system_account[financial_statement_account_id]"
  click_on "Save"
end

Then('the system account {string} shows {string}') do |label, account_name|
  kind = FundLedgerSystemAccount::KINDS.find { |_, v| v[1] == label }.first
  expect(page).to have_css("#fl_system_account_#{kind}", text: account_name)
end

When('I click Switch on and confirm') do
  find("#fl_switch_on").click
  expect(page).to have_css("#confirmModal", visible: true)
  within("#confirmModal") { click_on "Proceed" }
end

When('I click Use as bank statement balance for {string}') do |rule_label|
  rule = FinancialStatementMappingRule.where(fund_id: @fund.id).find { |r| r.key_label == rule_label }
  click_on "fl_use_bank_statement_#{rule.id}"
end

Then('the bank statement balance is {string} {string}') do |entry_type, name|
  setting = fl_setting.reload
  expect([setting.bank_statement_entry_type, setting.bank_statement_entry_name]).to eq([entry_type, name])
end

Then('the rule {string} is excluded') do |rule_label|
  rule = FinancialStatementMappingRule.where(fund_id: @fund.id).find { |r| r.key_label == rule_label }
  expect(rule.excluded).to be(true)
end

# H37: one line debited, the other credited (the form's Debit / Credit boxes)
When('I fill a new journal debiting {string} {string} and crediting {string} {string}') do |a1, v1, a2, v2|
  visit new_fund_ledger_journal_path(fund_id: @fund.id)
  fill_in "fund_ledger_journal[description]", with: "Management fee Q1 paid to manager"
  rows = all("[data-fund-ledger-journal-target='line']")
  rows[0].find("select").select(a1, match: :first)
  rows[0].find("input[data-fl-side='debit']").fill_in(with: v1)
  rows[1].find("select").select(a2, match: :first)
  rows[1].find("input[data-fl-side='credit']").fill_in(with: v2)
end

# | account | lakh | — the saved lines in each account's natural sign
Then('the journal\'s lines are:') do |table|
  lines = @fl_journal.reload.lines.includes(:account).map { |line| [line.account.name, fl_lakh(line.amount_cents)] }
  expect(lines).to match_array(table.raw.map { |name, lakh| [name, lakh.to_d] })
end

Then('the journal page shows {string} as a debit of {string}') do |account, amount|
  visit fund_ledger_journal_path(@fl_journal)
  row = find("#fl_journal_lines tbody tr", text: account)
  expect(row.all("td")[2].text).to include(amount)
  expect(row.all("td")[3].text).to eq("")
end

Then('the balance line says {string}') do |text|
  expect(page).to have_css("#fl_balance_line", text:)
end

Then('Save draft is {word}') do |state|
  expect(find("#fl_save_journal").disabled?).to eq(state == "disabled")
end

When('I save the draft') do
  click_on "Save draft"
  expect(page).to have_css("#fl_journal_status")
  @fl_journal = FundLedgerJournal.order(:id).last
end

When('I open the journal') do
  visit fund_ledger_journal_path(@fl_journal)
end

Then('Approve is disabled with {string}') do |text|
  expect(page).to have_css("#fl_approve_disabled")
  expect(page).to have_text(text)
end

### Direct requests (security) ##################################################

When('I send a direct {word} to {string}') do |verb, target|
  @fl_journal ||= FundLedgerJournal.where(fund_id: @fund.id).order(:id).last
  path = case target
         when "the Ledger tab", "Close the period" then fund_ledger_setting_path(fund_id: @fund.id)
         when "the Setup page" then setup_home_financial_statements_path(fund_id: @fund.id)
         when "How CapHive records events" then events_fund_ledger_setting_path(fund_id: @fund.id)
         when "switch on" then switch_on_fund_ledger_setting_path(fund_id: @fund.id)
         when "the Bank system account" then fund_ledger_system_account_path("bank", fund_id: @fund.id)
         when "the journals list" then fund_ledger_journals_path(fund_id: @fund.id)
         when "new journal" then fund_ledger_journals_path
         when "approve the journal" then approve_fund_ledger_journal_path(@fl_journal)
         when "the journal" then fund_ledger_journal_path(@fl_journal)
         when "the Transactions page" then fund_ledger_transactions_path(fund_id: @fund.id)
         when "download the Transactions" then download_fund_ledger_transactions_path(fund_id: @fund.id)
         when "new split" then fund_ledger_splits_path
         when "the ledger support" then support_financial_statement_path(@fs_statement)
         else raise "Unknown target #{target}"
         end
  params = case target
           when "the Bank system account" then { fund_ledger_system_account: { financial_statement_account_id: @fl_target_account_id || fl_account('HDFC Current A/c 0123').id } }
           when "new journal" then { fund_ledger_journal: { fund_id: @fund.id, journal_date: "2026-06-10", description: "x", kind: "payment" } }
           when "the journal" then { fund_ledger_journal: { description: "Changed", status: "approved", approved_by_id: @ravi.id } }
           when "new split" then { fund_ledger_split: { fund_id: @fund.id, part: "distribution_deductions", basis: "fee", name: "Carry",
                                                        financial_statement_account_id: fl_account("Payables").id } }
           else {}
           end
  if verb == "GET"
    visit path
  else
    page.driver.submit verb.downcase.to_sym, path, params
  end
end

Given('the system account update names Silver Fund I\'s account') do
  @fl_target_account_id = @silver_account.id
end

Then('the ledger request is refused') do
  expect(page).to have_text("Access Denied").or have_text("not authorized").or have_text("could not be found")
end

Then('the Bank system account still points at {string}') do |name|
  expect(FundLedgerSystemAccount.find_by!(fund_id: @fund.id, kind: "bank").account.name).to eq(name)
end

Then('the journal is still a draft described {string}') do |text|
  journal = @fl_journal.reload
  expect([journal.status, journal.description]).to eq(["draft", text])
end

Then('the rule is saved') do
  expect(@fl_rule_saved).to be(true), @fl_rule_errors.inspect
end

When('Meera sets the drawdown fee treatment to {string}') do |treatment|
  fl_setting.update!(drawdown_fee_treatment: treatment)
end

Then('the drawdown fee treatment is {string}') do |label|
  expect(fl_setting.reload.fee_treatment_label).to eq(label)
end

# X13: "Account=lakh;Account=lakh"
When('Meera saves a {word} journal dated {string} with the lines {string}') do |kind, date, lines|
  pairs = lines.split(";").map { |pair| pair.split("=", 2).map(&:strip) }
  @fl_journal = fl_journal(pairs, kind:, date:, description: "Shape check")
end

Given('a draft statement set from {string} to {string}') do |from, to|
  FinancialStatement.create!(fund: @fund, entity_id: @fund.entity_id, start_date: Date.parse(from), end_date: Date.parse(to), status: "draft")
end

Then('I see the journal\'s Attachments panel') do
  expect(page).to have_css("#fl_attachments", text: "Attachments")
end

### Phase 2: legs and figures ###################################################

module FundLedgerRecordsWorld
  # Rows go in with insert_all: the recipes read these tables with SQL only, and the models' callbacks (journeys,
  # folders, notices) are not what is under test
  def fl_insert(model, attrs)
    now = Time.current
    model.insert_all!([attrs.merge(created_at: now, updated_at: now)])
    model.unscoped.order(:id).last
  end

  def fl_lp
    @fl_lp ||= begin
      investor_entity = FactoryBot.create(:entity, name: "LP Holdings", entity_type: "Investor")
      investor = fl_insert(Investor, entity_id: @fund.entity_id, investor_entity_id: investor_entity.id, investor_name: "LP Holdings", category: "LP")
      commitment = fl_insert(CapitalCommitment, entity_id: @fund.entity_id, fund_id: @fund.id, investor_id: investor.id, folio_id: "F-1")
      [investor, commitment]
    end
  end

  def fl_portco(name)
    @fl_portcos ||= {}
    @fl_portcos[name] ||= begin
      company_entity = FactoryBot.create(:entity, name:, entity_type: "Company")
      company = fl_insert(Investor, entity_id: @fund.entity_id, investor_entity_id: company_entity.id, investor_name: name, category: "Portfolio Company")
      # Every holding is of an instrument, as in real data: the "Holdings at cost" check (E91) looks up its valuation
      instrument = fl_insert(InvestmentInstrument, entity_id: @fund.entity_id, portfolio_company_id: company.id, name: "Equity")
      aggregate = fl_insert(AggregatePortfolioInvestment, entity_id: @fund.entity_id, fund_id: @fund.id, portfolio_company_id: company.id,
                                                          investment_instrument_id: instrument.id)
      [company, aggregate]
    end
  end

  def fl_call(due, called, fee: "0", paid: nil, paid_on: nil)
    investor, commitment = fl_lp
    call = fl_insert(CapitalCall, entity_id: @fund.entity_id, fund_id: @fund.id, name: "Drawdown #{due}", due_date: Date.parse(due))
    remittance = fl_insert(CapitalRemittance, entity_id: @fund.entity_id, fund_id: @fund.id, capital_call_id: call.id, investor_id: investor.id,
                                              capital_commitment_id: commitment.id, call_amount_cents: fl_cents(called), capital_fee_cents: fl_cents(fee))
    return remittance unless paid

    fl_insert(CapitalRemittancePayment, entity_id: @fund.entity_id, fund_id: @fund.id, capital_remittance_id: remittance.id,
                                        amount_cents: fl_cents(paid), payment_date: Date.parse(paid_on))
    remittance
  end

  def fl_distribution_payment(date, gross:, tax: "0", reinvested: "0", completed: true)
    investor, commitment = fl_lp
    distribution = fl_insert(CapitalDistribution, entity_id: @fund.entity_id, fund_id: @fund.id, title: "Distribution #{date}", distribution_date: Date.parse(date))
    net = fl_cents(gross) - fl_cents(tax) - fl_cents(reinvested)
    fl_insert(CapitalDistributionPayment, entity_id: @fund.entity_id, fund_id: @fund.id, capital_distribution_id: distribution.id,
                                          investor_id: investor.id, capital_commitment_id: commitment.id, payment_date: Date.parse(date), completed:,
                                          gross_payable_cents: fl_cents(gross), net_payable_cents: net, tax_with_fees_cents: fl_cents(tax),
                                          reinvestment_with_fees_cents: fl_cents(reinvested))
  end

  def fl_trade(company, date, quantity:, amount:, cost_of_sold: "0")
    portco, aggregate = fl_portco(company)
    fl_insert(PortfolioInvestment, entity_id: @fund.entity_id, fund_id: @fund.id, portfolio_company_id: portco.id,
                                   aggregate_portfolio_investment_id: aggregate.id, investment_instrument_id: aggregate.investment_instrument_id,
                                   investment_date: Date.parse(date), quantity:,
                                   amount_cents: fl_cents(amount), cost_of_sold_cents: -fl_cents(cost_of_sold), excused_folio_ids: [])
  end

  def fl_entry(entry_type, name, date, lakh, cumulative: false)
    AccountEntry.create!(entity_id: @fund.entity_id, fund: @fund, entry_type:, name:, reporting_date: Date.parse(date),
                         amount_cents: fl_cents(lakh), cumulative:)
  end

  def fl_preview(from = "2026-04-01", to = "2026-06-30")
    @fl_preview = FinancialStatementCalculator.call(fund: @fund, start_date: Date.parse(from), end_date: Date.parse(to))
  end

  def fl_figure(account_name, column = "balance")
    fl_preview unless @fl_preview
    fl_lakh(@fl_preview.figures.dig(fl_account(account_name).id, column).to_d)
  end

  def fl_check(key, result = @fl_preview)
    result.checks.find { |c| c["key"] == key }
  end
end
World(FundLedgerRecordsWorld)

# business-rules.md#shared-setup, quarter Q1 FY27: Drawdown 3, collection, PortCo A buy, PortCo B sale, Distribution 2,
# fee and audit-fee entries, Cash In Hand, journal #14; holding values 30 at 31 Mar and 35 at 30 Jun 2026
Given('Alpha AIF I has its Q1 FY27 records') do
  step "the ledger system accounts are set" unless FundLedgerSystemAccount.exists?(fund_id: @fund.id)
  step "the opening balance is approved"
  FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type: "Cash In Hand", name: "", excluded: true)
  fl_setting.update!(enabled: true, bank_statement_entry_type: "Cash In Hand", bank_statement_entry_name: "Cash In Hand")
  # Before go-live: ignored by the recipes (the opening journal holds them)
  fl_trade("PortCo B", "2025-01-10", quantity: 50, amount: "40")
  fl_trade("Others", "2024-06-01", quantity: 360, amount: "360")
  # The quarter
  @fl_drawdown = fl_call("2026-04-01", "100", paid: "95", paid_on: "2026-04-15")
  fl_trade("PortCo A", "2026-05-02", quantity: 100, amount: "120")
  fl_trade("PortCo B", "2026-05-20", quantity: -50, amount: "60", cost_of_sold: "40")
  fl_distribution_payment("2026-05-25", gross: "50", tax: "2")
  fl_entry("Fees", "Management Fee", "2026-06-30", "4")
  fl_entry("Fees", "GST on Mgmt Fee", "2026-06-30", "0.72")
  fl_entry("Non Deal Expense", "Audit Fees", "2026-06-30", "2")
  fl_entry("Cash In Hand", "Cash In Hand", "2026-06-30", "30.23", cumulative: true)
  ApprovalMakerCache.reset
  @fl_journal = fl_journal([["Management fee payable", "-4.72"], ["HDFC Current A/c 0123", "-4.72"]], date: "2026-06-10",
                                                                                                      description: "Management fee Q1 paid to manager")
  @fl_journal.update_columns(status: "approved", approved_by_id: @ravi.id, approved_at: Time.current)
  step %(the holdings' unrealised gain is "30" on "2026-03-31" and "35" on "2026-06-30")
end

# D13: fair value − remaining cost of the holdings at a date (existing AggregatePortfolioInvestment logic, stubbed here)
Given('the holdings\' unrealised gain is {string} on {string} and {string} on {string}') do |v1, d1, v2, d2|
  values = { Date.parse(d1) => fl_cents(v1), Date.parse(d2) => fl_cents(v2) }
  allow_any_instance_of(FundLedgerLegDeriver).to receive(:unrealised_at) { |_deriver, date| values.fetch(date, values[Date.parse(d1)]) }
end

Given('an account entry {string} {string} of {string} on {string}') do |entry_type, name, lakh, date|
  fl_entry(entry_type, name, date, lakh)
end

Given('a call of {string} due {string} paid {string} on {string}') do |called, due, paid, paid_on|
  fl_call(due, called, paid:, paid_on:)
end

Given('Drawdown 3 included a fee of {string}') do |fee|
  @fl_drawdown.update_columns(capital_fee_cents: fl_cents(fee))
end

Given('a completed distribution payment on {string} of gross {string} with {string} reinvested') do |date, gross, reinvested|
  fl_distribution_payment(date, gross:, reinvested:)
end

Given('a {word} journal dated {string} moving {string} out of the bank') do |status, date, lakh|
  ApprovalMakerCache.reset
  journal = fl_journal([["HDFC Current A/c 0123", "-#{lakh}"], ["Payables", "-#{lakh}"]], date:, description: "Pending")
  journal.update_columns(status:)
end

Given('{string} flips its sign') do |name|
  fl_account(name).update!(flip_sign: true)
end

Given('there is no bank statement balance entry') do
  AccountEntry.where(fund_id: @fund.id, entry_type: "Cash In Hand").delete_all
end

Given('Directors\' fees is added after go-live with no rule and {string} mapped to it') do |lakh|
  account = FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name: "Directors' fees", account_type: "expense")
  FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type: "Non Deal Expense", name: "Director Sitting Fees", account:)
  fl_entry("Non Deal Expense", "Director Sitting Fees", "2026-06-30", lakh)
end

When('I preview the ledger from {string} to {string}') do |from, to|
  @fl_preview = nil
  fl_preview(from, to)
end

# E91: the test FundLedgerLegDeriver#unrealised_at uses to carry a holding at cost — no accepted valuation by the date
Then('{string} has no valuation on {string}, so it is carried at cost') do |company, date|
  _portco, holding = fl_portco(company)
  holding = AggregatePortfolioInvestment.find(holding.id)
  expect(holding.net_quantity_on(Date.parse(date))).not_to be_zero
  expect(holding.accepted_valuation_on(Date.parse(date))).to be_nil
end

When('I preview Q1 FY27') do
  @fl_preview = nil
  fl_preview
end

Then('the ledger figure {string} is {string}') do |account_name, lakh|
  expect(fl_figure(account_name)).to eq(lakh.to_d)
end

Then('the ledger figure {string} for the period is {string}') do |account_name, lakh|
  expect(fl_figure(account_name, "period")).to eq(lakh.to_d)
end

Then('the preview check {string} is {string}') do |key, status|
  check = fl_check(key)
  expect(check&.dig("status")).to eq(status), check.inspect
end

Then('the preview check {string} says {string}') do |key, text|
  expect(fl_check(key).values_at("note").join).to include(text)
end

Then('the preview has no {string} check') do |key|
  expect(fl_check(key)).to be_nil
end

Then('the leg deriver was not used') do
  expect(FundLedgerLegDeriver).not_to have_received(:balances)
end

Given('the leg deriver is watched') do
  allow(FundLedgerLegDeriver).to receive(:balances).and_call_original
end

Then('the statement line for {string} is {string}') do |account_name, lakh|
  entry = AccountEntry.where(fund_id: @fund.id, entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE,
                             name: "#{FinancialStatementCalculator::FS_NAME_PREFIX}#{account_name}", reporting_date: @fs_statement.end_date).first
  expect(fl_lakh(entry.amount_cents)).to eq(lakh.to_d)
end

Then('the statement set check {string} is {string}') do |key, status|
  check = @fs_statement.reload.checks_list.find { |c| c["key"] == key }
  expect(check&.dig("status")).to eq(status), @fs_statement.checks_list.inspect
end

When('Meera locks the statement set with reason {string}') do |reason|
  @fl_lock_error = nil
  FinancialStatementLock.call(@fs_statement.reload, user: @meera, reason: reason.presence)
rescue FinancialStatementLock::Refused => e
  @fl_lock_error = e.message
end

Then('locking is refused with {string}') do |text|
  expect(@fl_lock_error).to include(text)
end

Then('the statement set is locked with reason {string}') do |reason|
  statement = @fs_statement.reload
  expect([statement.status, statement.lock_reason, statement.frozen_data["lock_reason"]]).to eq(["locked", reason, reason])
end

Then('the locked statement set still shows {string} of {string}') do |account_name, lakh|
  expect(fl_lakh(@fs_statement.reload.figures.dig(fl_account(account_name).id, "balance"))).to eq(lakh.to_d)
end

When('the entity offers the fund ledger again') do
  @fund.entity.permissions.set(:enable_fund_ledger)
  @fund.entity.save!
end

### Phase 3: drill-down, tax summary, Excel #######################################

Given('{string} has tax type {string}') do |account_name, tax_type|
  account = fl_account(account_name)
  setting = account.ledger_setting || account.build_ledger_setting(fund: @fund, entity_id: @fund.entity_id)
  setting.tax_type = tax_type
  @fl_tax_saved = setting.save
  @fl_tax_errors = setting.errors.full_messages
end

Then('the tax type is refused with {string}') do |text|
  expect(@fl_tax_saved).to be(false)
  expect(@fl_tax_errors.join(" | ")).to include(text)
end

# E40: distinct names under the Interest any-name rule, so each entry is its own drill-down line
Given('{int} interest entries of {string} each in Q1 FY27') do |count, lakh|
  now = Time.current
  rows = (1..count).map do |i|
    { entity_id: @fund.entity_id, fund_id: @fund.id, entry_type: "Interest", name: "Interest #{i}",
      reporting_date: Date.new(2026, 4, 1) + (i % 90), amount_cents: fl_cents(lakh), cumulative: false, created_at: now, updated_at: now }
  end
  AccountEntry.insert_all!(rows)
end

# One account's drill-down for Q1 FY27, as the popup builds it (shared: nil) or as the Excel sheet does (shared: a Hash).
# The statement figures (@fl_preview) must be worked out first.
def fl_drilldown(account, column, shared: nil)
  context = FundLedgerContext.for(@fund, start_date: Date.new(2026, 4, 1), end_date: Date.new(2026, 6, 30))
  from = { "balance" => context.base_date, "period" => Date.new(2026, 4, 1), "ytd" => Date.new(2026, 4, 1) }.fetch(column)
  FundLedgerLegs.new(context, account:, from:, to: Date.new(2026, 6, 30), figure_cents: @fl_preview.figures.dig(account.id, column), shared:)
end

When('I open the drill-down of {string} for the {word} column, page {int}') do |account_name, column, page|
  @fl_preview = nil
  fl_preview
  @fl_legs = fl_drilldown(fl_account(account_name), column).page(page)
end

# E59: the SQL the popup itself runs against account_entries (the figures preview above it is left out)
When('I open the drill-down of {string} for the balance column, counting the account_entries queries') do |account_name|
  @fl_preview = nil
  fl_preview
  legs = fl_drilldown(fl_account(account_name), "balance")
  @fl_entry_sql = []
  counter = lambda do |_name, _start, _finish, _id, payload|
    next if payload[:name] == "SCHEMA" || !payload[:sql].match?(/\baccount_entries\b/i)

    # SQLite sends values as binds ("entry_type" = ?), MySQL inline: keep both with the statement
    @fl_entry_sql << "#{payload[:sql]} #{Array(payload[:type_casted_binds]).inspect}"
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { @fl_legs = legs.page(1) }
end

Then('the drill-down ran {int} account_entries queries') do |count|
  expect(@fl_entry_sql.size).to eq(count), @fl_entry_sql.join("\n")
end

# The unfiltered query names no entry type except the excluded "Financial Statement", so naming this one means it filters
Then('each of them reads only entry type {string}') do |entry_type|
  @fl_entry_sql.each do |sql|
    expect(sql).to include(entry_type)
    expect(sql).not_to include("Non Deal Expense")
  end
end

# E59: the Excel sheet's shared queries give every account exactly the legs its own popup shows
Then('every account\'s Excel legs match its drill-down for the balance column') do
  @fl_preview = nil
  fl_preview
  shared = {}
  FinancialStatementAccount.where(fund_id: @fund.id).order(:name).each do |account|
    alone = fl_drilldown(account, "balance").legs.map(&:to_h)
    expect(fl_drilldown(account, "balance", shared:).legs.map(&:to_h)).to eq(alone), account.name
  end
end

Then('the drill-down shows {int} lines of {int}, {int} pages') do |shown, count, pages|
  expect([@fl_legs[:legs].size, @fl_legs[:count], @fl_legs[:pages]]).to eq([shown, count, pages])
end

Then('the drill-down total is {string}') do |lakh|
  expect(fl_lakh(@fl_legs[:total_cents])).to eq(lakh.to_d)
end

Then('every drill-down line is dated on or after {string}') do |date|
  expect(@fl_legs[:legs].map(&:date).min).to be >= Date.parse(date)
end

Then('the tax summary shows {string} of {string} for the period') do |label, lakh|
  row = FundLedgerTaxSummary.new(@fs_statement.reload).rows.find { |r| r[:label] == label }
  expect(row).not_to be_nil, FundLedgerTaxSummary.new(@fs_statement).rows.inspect
  expect(fl_lakh(row[:period])).to eq(lakh.to_d)
end

When('I open the statement set as {word}') do |name|
  @user = fl_user(name)
  steps %(
    And I am signed in as the current user
  )
  visit financial_statement_path(@fs_statement)
  expect(page).to have_css("#fs_period")
end

When('I click the {string} figure for the {word} column') do |account_name, column|
  find("#fl_drill_#{fl_account(account_name).id}_#{column}").click
end

Then('the drill-down popup totals {string} with {int} lines') do |amount, lines|
  within("#fl_legs_modal") do
    expect(page).to have_css("#fl_legs_total", text: amount)
    expect(page).to have_css("#fl_legs_table tbody tr", count: lines)
    expect(page).to have_no_css(".btn-outline-danger, .btn-outline-success")
  end
end

When('I send a direct GET to the drill-down of {string}') do |account_name|
  visit legs_financial_statement_path(@fs_statement, account_id: fl_account(account_name).id, column: "balance")
end

### Phase 4: chart builder ######################################################

Given('Golden Capital has a fund {string} with no statement accounts') do |name|
  @fl_funds ||= {}
  @fl_funds[name] = FactoryBot.create(:fund, entity: @fund.entity, name:, currency: "INR")
end

Given('{string} already has the {word} account {string}') do |fund_name, type, account_name|
  fund = fl_named_fund(fund_name)
  FinancialStatementSetup.ensure!(fund)
  FinancialStatementAccount.create!(fund:, entity_id: fund.entity_id, name: account_name, account_type: type)
end

Given('{string} is already the Bank system account in {string}') do |account_name, fund_name|
  fund = fl_named_fund(fund_name)
  account = FinancialStatementAccount.find_by!(fund_id: fund.id, name: account_name)
  FundLedgerSystemAccount.create!(fund:, entity_id: fund.entity_id, kind: "bank", account:)
end

When('Meera applies the {string} template to {string}') do |key, fund_name|
  @fl_chart = FundLedgerChartBuilder.apply_template(fund: fl_named_fund(fund_name), key:)
end

When('Meera copies the chart of {string} into {string}') do |source, target|
  @fl_chart = FundLedgerChartBuilder.copy_from(source: fl_named_fund(source), target: fl_named_fund(target))
end

# Template and copy both report these three; Copy from fund also reports its mapping rules (next step)
Then('the chart result is {int} created, {int} skipped, {int} system accounts set') do |created, skipped, set|
  expect(@fl_chart.slice(:created, :skipped, :system_accounts_set)).to eq(created:, skipped:, system_accounts_set: set)
end

Then('the copy result is {int} mapping rules copied and {int} skipped') do |copied, skipped|
  expect(@fl_chart.slice(:rules_copied, :rules_skipped)).to eq(rules_copied: copied, rules_skipped: skipped)
end

Then('{string} has {int} statement accounts and {int} system accounts') do |fund_name, accounts, system_accounts|
  fund = fl_named_fund(fund_name)
  expect([FinancialStatementAccount.where(fund_id: fund.id).count, FundLedgerSystemAccount.where(fund_id: fund.id).count]).to eq([accounts, system_accounts])
end

Then('{string} of {string} is on the {string} statement') do |account_name, fund_name, kind|
  fund = fl_named_fund(fund_name)
  account = FinancialStatementAccount.find_by!(fund_id: fund.id, name: account_name)
  expect(FinancialStatementLayoutRow.joins(:definition)
                                    .exists?(financial_statement_account_id: account.id, financial_statement_definitions: { kind: })).to be(true)
end

Then('{string} of {string} settles against {string}') do |account_name, fund_name, target|
  fund = fl_named_fund(fund_name)
  setting = FinancialStatementAccount.find_by!(fund_id: fund.id, name: account_name).ledger_setting
  expect(setting&.settles_against&.name).to eq(target)
end

Then('the Bank system account of {string} is {string}') do |fund_name, account_name|
  fund = fl_named_fund(fund_name)
  expect(FundLedgerSystemAccount.find_by!(fund_id: fund.id, kind: "bank").account.name).to eq(account_name)
end

# Copy from fund: the same rules (entry type, name), each going to the account of the same name, or Excluded
Then('{string} has the mapping rules of {string} and no journals') do |fund_name, source_name|
  fund = fl_named_fund(fund_name)
  rules = ->(f) { FinancialStatementMappingRule.where(fund_id: f.id).includes(:account).map { |r| [r.entry_type, r.name.to_s, r.excluded ? "Excluded" : r.account.name] }.sort }
  expect(rules.call(fund)).to eq(rules.call(fl_named_fund(source_name)))
  expect(FundLedgerJournal.where(fund_id: fund.id).count).to eq(0)
end

Then('{string} has no mapping rules and no journals') do |fund_name|
  fund = fl_named_fund(fund_name)
  expect([FinancialStatementMappingRule.where(fund_id: fund.id).count, FundLedgerJournal.where(fund_id: fund.id).count]).to eq([0, 0])
end

Given('Uma can edit {string} but only read {string}') do |editable, readable|
  @uma = fl_make_user("Uma", roles: %i[employee])
  { editable => :update, readable => :read }.each do |name, permission|
    access = AccessRight.new(entity_id: @fund.entity_id, owner: fl_named_fund(name), user_id: @uma.id)
    access.permissions.set(:read)
    access.permissions.set(permission)
    access.save!
  end
end

When('{word} sends a direct request to copy the chart of {string} into {string}') do |name, source, target|
  @user = name == "Uma" ? @uma : fl_user(name)
  steps %(
    And I am signed in as the current user
  )
  source_fund = source == "Silver Fund I" ? @silver_fund : fl_named_fund(source)
  page.driver.submit :post, copy_chart_fund_ledger_setting_path(fund_id: fl_named_fund(target).id), { source_fund_id: source_fund.id }
end

When('Meera sends a direct request to apply the template {string} to {string}') do |key, fund_name|
  @user = @meera
  steps %(
    And I am signed in as the current user
  )
  page.driver.submit :post, apply_template_fund_ledger_setting_path(fund_id: fl_named_fund(fund_name).id), { template: key }
end

When('Meera sends a direct request to create the {string} account in {string}') do |kind, fund_name|
  @user = @meera
  steps %(
    And I am signed in as the current user
  )
  page.driver.submit :post, create_account_fund_ledger_system_account_path(kind, fund_id: fl_named_fund(fund_name).id), { name: "Drawdown receivable" }
end

### Demo data rake task ##########################################################

When('the ledger demo seeder runs on {string}') do |fund_name|
  @fl_demo_log = FundLedgerDemoSeeder.new(fl_named_fund(fund_name), out: nil).run
end

When('the ledger demo seeder plans {string}') do |fund_name|
  @fl_demo_plan = FundLedgerDemoSeeder.new(fl_named_fund(fund_name), out: nil).plan
end

Then('the demo plan mentions {string}') do |text|
  expect(@fl_demo_plan.join(" | ")).to include(text)
end

Then('{string} has nothing from the ledger demo') do |fund_name|
  fund = fl_named_fund(fund_name)
  expect([FundLedgerJournal.where(fund_id: fund.id).count, FundLedgerSetting.where(fund_id: fund.id).count]).to eq([0, 0])
end

Then('{string} has the ledger on with demo journals {string}') do |fund_name, statuses|
  fund = fl_named_fund(fund_name)
  expect(FundLedgerSetting.find_by!(fund_id: fund.id).enabled).to be(true), @fl_demo_log.inspect
  got = FundLedgerJournal.where(fund_id: fund.id).order(:id).pluck(:status)
  expect(got.tally).to eq(statuses.split(", ").map(&:split).to_h { |n, st| [st, n.to_i] })
end

Then('the demo quarter of {string} shows a cash check warning and a balanced Balance Sheet') do |fund_name|
  fund = fl_named_fund(fund_name)
  go_live = FundLedgerSetting.find_by!(fund_id: fund.id).go_live_date
  result = FinancialStatementCalculator.call(fund:, start_date: go_live, end_date: (go_live + 2.months).end_of_month)
  statuses = result.checks.to_h { |c| [c["key"], c["status"]] }
  expect(statuses.values_at("balance", "cash")).to eq(%w[passed warning]), result.checks.inspect
end

### Review findings (E49–E57) #####################################################

When('Meera changes the type of {string} to {string}') do |name, type|
  account = fl_account(name)
  @fl_type_saved = account.update(account_type: type)
  @fl_type_errors = account.errors.full_messages
end

Then('the type change is refused with {string}') do |text|
  expect(@fl_type_saved).to be(false)
  expect(@fl_type_errors.join(" | ")).to include(text)
end

When('Meera switches the ledger off for {string}') do |fund_name|
  @fl_switch = FundLedgerSwitch.call(fund: fl_named_fund(fund_name), user: @meera, on: false)
end

Then('{string} has no ledger settings row') do |fund_name|
  expect(FundLedgerSetting.exists?(fund_id: fl_named_fund(fund_name).id)).to be(false)
end

Given('that call is deleted') do
  CapitalCall.unscoped.where(fund_id: @fund.id).order(:id).last.update_columns(deleted_at: Time.current)
end

Given('Nina is an approver tagged {string}') do |tags|
  @nina = fl_make_user("Nina", roles: %i[company_admin approver], tags:)
end

Then('Nina has no fund ledger notifications') do
  ledger = Noticed::Notification.where(recipient: @nina).includes(:event).map(&:event).grep(FundLedgerNotifier)
  expect(ledger.size).to eq(0)
end

When('the fund\'s journals are deleted with the fund') do
  @fl_delete_error = nil
  @fund.fund_ledger_journals.reload.destroy_all
rescue StandardError => e
  @fl_delete_error = e
end

Then('the journals are gone without an error') do
  expect(@fl_delete_error).to be_nil
  expect(FundLedgerJournal.where(fund_id: @fund.id).count).to eq(0)
end

When('I open the journals list as {word}') do |name|
  @user = fl_user(name)
  steps %(
    And I am signed in as the current user
  )
  visit fund_ledger_journals_path(fund_id: @fund.id)
end

# H39: the tab the list opened on (needs_approval | mine | waiting | approved | all) and how many journals it lists
Then('the journals list is on {string} with {int} journal(s)') do |view, count|
  expect(page).to have_css("#fl_view_#{view}.active")
  expect(page).to have_css("#fl_journals_table tbody tr[id^='fund_ledger_journal_']", count:)
end

Then('the journals list shows a size of {string}') do |amount|
  expect(page).to have_css("#fl_journals_table", text: amount)
end

### X14 / E58: owner-defined attachment limit ######################################

def fl_document_errors(owner, megabytes)
  path = Rails.root.join("tmp/fl_attachment_#{SecureRandom.hex(4)}.pdf")
  File.binwrite(path, "%PDF-1.4\n#{'0' * ((megabytes * 1024 * 1024) - 9)}")
  document = Document.new(name: "Attachment #{SecureRandom.hex(2)}", entity_id: owner.entity_id, owner:, file: File.open(path))
  document.valid?
  document.errors[:file]
ensure
  FileUtils.rm_f(path) if path
end

When('Meera attaches a {int} MB PDF to the journal') do |megabytes|
  @fl_file_errors = fl_document_errors(@fl_journal.reload, megabytes)
end

When('a {int} MB PDF is uploaded to the fund\'s documents') do |megabytes|
  @fl_file_errors = fl_document_errors(@fund, megabytes)
end

Then('the attachment is refused with {string}') do |text|
  expect(@fl_file_errors.map { |e| "File #{e}" }.join(" | ")).to include(text)
end

Then('the attachment is not refused for its size') do
  expect(@fl_file_errors.grep(/can be up to/)).to be_empty
end

### ⑨ Transactions page (day book) ###############################################
# business-rules.md#6-transactions-page--phase-5 (H23–H25, E60–E66, X23, X24). Amounts in steps are ₹ lakh; the page
# shows rupees, so expectations go through the page's own formatter (fs_amount).

module FundLedgerDayBookWorld
  # A lakh amount as the page prints it ("50" → "₹50,00,000.00"); blank stays blank
  def fl_rupees(lakh)
    return "" if lakh.to_s.strip.empty?

    ApplicationController.helpers.fs_amount(fl_cents(lakh), @fund, decimals: 2)
  end

  def fl_day_book_visit(params = {})
    @fl_day_book_params = { fund_id: @fund.id }.merge(params)
    visit fund_ledger_transactions_path(@fl_day_book_params)
  end

  # The block (tbody) of the transaction whose label contains the text
  def fl_txn_block(label)
    find("#fl_txn_list .fl-txn", text: label, match: :first)
  end
end
World(FundLedgerDayBookWorld)

Given('the ledger is not on') do
  fl_setting.update!(enabled: false)
end

When('I open the Transactions page from {string} to {string}') do |from, to|
  fl_day_book_visit(from:, to:)
end

When('I open the Transactions page with no filters') do
  fl_day_book_visit
end

# source / search / account (an account name, turned into its id) / from with a bad value, on top of the dates above
When('I filter the Transactions page by {word} {string}') do |filter, value|
  value = fl_account(value).id if filter == "account_id"
  fl_day_book_visit((@fl_day_book_params || {}).except(:fund_id).merge(filter.to_sym => value))
end

# fund-ledger-simplify: the day book is All transactions, a pill under Accounts
When('I open All transactions from the Accounts tab') do
  visit financial_statement_mappings_path(fund_id: @fund.id)
  find("a#fs_pill_day_book").click
  expect(page).to have_css("#fl_txn_explainer")
end

Then('the Transactions page lists {int} transaction(s)') do |count|
  expect(page).to have_css("#fl_txn_list .fl-txn", count:)
end

Then('the account ledger lists {int} transaction(s)') do |count|
  # The shared lines table (fund-ledger-simplify K8) opens with a "Balance before …" row: count only the lines
  expect(page).to have_css("#fl_txn_account_table tbody tr[data-line-key]", count:)
end

# Every line of the block, in order: | account | debit | credit | (lakh; debits first)
Then('the transaction {string} has the lines:') do |label, table|
  rows = fl_txn_block(label).all("table.fl-txn-lines tbody tr").map do |tr|
    cells = tr.all("td").last(3).map { |td| td.text.strip }
    # The account is the cell's link; the line under it says why it is there (fund-ledger-simplify Layer 1)
    account = tr.all("td").last(3).first.first("a", minimum: 0)&.text || cells[0]
    [account.sub(/\s+(gross|paid \(net\)|tax withheld|reinvested|deducted from distribution|offset account|fee)\z/, ""), cells[1], cells[2]]
  end
  expected = table.raw.drop(1).map { |account, debit, credit| [account, fl_rupees(debit), fl_rupees(credit)] }
  expect(rows).to eq(expected)
end

Then('the transaction {string} shows {string}') do |label, text|
  expect(fl_txn_block(label)).to have_text(text)
end

Then('the transaction {string} is not listed') do |label|
  expect(page).to have_no_css("#fl_txn_list .fl-txn", text: label)
end

Then('the Transactions totals are {string} on both sides and {string}') do |lakh, status|
  expect(find("#fl_txn_debit_total").text).to eq(fl_rupees(lakh))
  expect(find("#fl_txn_credit_total").text).to eq(fl_rupees(lakh))
  expect(page).to have_css("#fl_txn_balanced", text: status)
end

Then('the Transactions debits are {string} and the credits {string}') do |debit, credit|
  expect(find("#fl_txn_debit_total").text).to eq(fl_rupees(debit))
  expect(find("#fl_txn_credit_total").text).to eq(fl_rupees(credit))
end

Then('the Transactions stats cards count {int} all, {int} from records, {int} entries and {int} journals') do |all, records, entries, journals|
  expect([all, records, entries, journals].map(&:to_s)).to eq(%w[all records entries journal].map { |k| find("#fl_txn_count_#{k}").text })
end

Then('the first transaction is dated {string}') do |date|
  expect(first("#fl_txn_list .fl-txn [data-date]").text).to eq(I18n.l(Date.parse(date)))
end

# H24: the running balance after each transaction, and the closing balance = the statement figure for the period
Then('the account ledger balances run {string}') do |lakhs|
  # The India site shows the side after the amount (Tally: "₹50,00,000.00 Dr"); compare the amount only
  shown = all("#fl_txn_account_table tbody td[data-balance]").map { |td| td.text.sub(/ (Dr|Cr)\z/, "") }
  expect(shown).to eq(lakhs.split(",").map { |l| fl_rupees(l.strip) })
end

Then('the account ledger of {string} closes on its statement figure for {string} to {string}') do |account_name, from, to|
  @fl_preview = nil
  fl_preview(from, to)
  figure = @fl_preview.figures.dig(fl_account(account_name).id, "balance").to_d
  # Amount only: the India site adds the side ("… Dr")
  expect(find("#fl_txn_account_closing").text.sub(/ (Dr|Cr)\z/, "")).to eq(ApplicationController.helpers.fs_amount(figure, @fund, decimals: 2))
end

# The shared lines table (fund-ledger-simplify K8): Particulars is the other side, with what happened in a muted line
# under it — compare the other side alone
module FundLedgerLinesWorld
  def fl_other_side_of(row)
    cell = row.find("td[data-other-side]")
    # Under the other side: what happened, then why the line is there (Layer 1) — both muted lines are removed
    cell.all("div.small").map(&:text).reduce(cell.text) { |text, muted| text.sub(muted, "") }.strip
  end
end
World(FundLedgerLinesWorld)

Then('the {string} row of the account ledger has the other side {string}') do |label, other|
  expect(fl_other_side_of(find("#fl_txn_account_table tbody tr", text: label, match: :first))).to eq(other)
end

When('I click Both sides on the {string} row of the account ledger') do |label|
  find("#fl_txn_account_table tbody tr", text: label, match: :first).click_link("Both sides")
end

Then('the Transactions page shows only that one transaction') do
  expect(page).to have_css("#fl_txn_one", text: "Showing one transaction")
  expect(page).to have_css("#fl_txn_list .fl-txn", count: 1)
end

Then('the Transactions page says the ledger is off') do
  expect(page).to have_css("#fl_txn_off", text: "The ledger is off for this fund")
  expect(page).to have_no_css("#fl_txn_list")
end

Then('the Accounts tab has no All transactions pill') do
  visit financial_statement_mappings_path(fund_id: @fund.id)
  expect(page).to have_css("#fs_accounts_pills")
  # All transactions (and How CapHive records events) are pills only while the ledger is on
  expect(page).to have_no_css("a#fs_pill_day_book")
end

# H25: the popup (rack_test renders its markup) — one line's other side, and its Both sides button
Then('the drill-down line {string} has the other side {string}') do |label, other|
  expect(fl_other_side_of(find("#fl_legs_table tbody tr", text: label, match: :first))).to eq(other)
end

When('I click Both sides on the drill-down line {string}') do |label|
  find("#fl_legs_table tbody tr", text: label, match: :first).click_link("Both sides")
end

# ⑨ Download Excel (E67–E70, X25): the button queues FundLedgerDayBookDownloadJob. As the account-entries download
# steps do, jobs go to the test queue while clicking, then only the download job is run (the Document's post-create
# job is not what is under test), and the queue goes back to inline.
module FundLedgerDownloadWorld
  def fl_run_day_book_download_jobs
    jobs = ActiveJob::Base.queue_adapter.enqueued_jobs.select { |job| job[:job] == FundLedgerDayBookDownloadJob }
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    jobs.each do |job|
      args = deep_strip_aj_keys(job[:kwargs] || job[:args].find { |a| a.is_a?(Hash) } || {}).symbolize_keys
      FundLedgerDayBookDownloadJob.new.perform(**args)
    end
    jobs.size
  ensure
    ActiveJob::Base.queue_adapter = :inline
  end

  # The newest generated Transactions file, read back with Roo: [sheet names, every row]
  def fl_day_book_download
    doc = Document.where(owner_tag: "Generated").where("name LIKE ?", "%-transactions-%").order(:id).last
    expect(doc).not_to be_nil, "no Transactions download was saved"
    path = Rails.root.join("tmp/fl_day_book_#{SecureRandom.hex(4)}.xlsx")
    File.binwrite(path, doc.file.open(&:read))
    sheet = Roo::Spreadsheet.open(path.to_s)
    [sheet.sheets, (sheet.first_row..sheet.last_row).map { |r| sheet.row(r) }]
  ensure
    FileUtils.rm_f(path) if path
  end
end
World(FundLedgerDownloadWorld)

When('I click Download Excel on the Transactions page') do
  @fl_docs = Document.count
  ActiveJob::Base.queue_adapter = :test
  click_button "Download Excel"
  expect(page).to have_text("Your Excel download is being prepared")
  expect(fl_run_day_book_download_jobs).to eq(1)
end

# E67: the file holds every transaction the page lists, with the same totals
Then('the Transactions download lists {int} transaction(s) with {string} on both sides') do |count, lakh|
  sheets, rows = fl_day_book_download
  expect(sheets).to eq(["Transactions"])
  total = rows.find { |r| r[0] == "Total" }
  expect(total[1]).to eq("#{count} #{'transaction'.pluralize(count)}")
  expect([total[4], total[5]].map { |v| v.to_d.round(2) }).to eq([fl_cents(lakh) / 100] * 2)
end

Then('the Transactions download has the lines of {string}:') do |label, table|
  _sheets, rows = fl_day_book_download
  lines = rows.select { |r| r[1].to_s.include?(label) }.map { |r| [r[3], r[4] && (r[4].to_d * 100), r[5] && (r[5].to_d * 100)] }
  expected = table.raw.drop(1).map { |account, debit, credit| [account, debit.presence && fl_cents(debit), credit.presence && fl_cents(credit)] }
  expect(lines).to eq(expected)
end

# E68: one account's ledger: its rows, and the closing balance (the last row)
Then('the account download of {string} has {int} transaction(s) closing at {string}') do |account_name, count, lakh|
  sheets, rows = fl_day_book_download
  expect(sheets).to eq(["Account ledger"])
  closing = rows.last
  expect(closing[1]).to eq("#{account_name} at #{I18n.l(Date.parse('2026-06-30'))} (#{count} #{'transaction'.pluralize(count)})")
  expect((closing[6].to_d * 100).round(2)).to eq(fl_cents(lakh))
end

Then('no Transactions download was made') do
  expect(Document.where(owner_tag: "Generated").where("name LIKE ?", "%-transactions-%")).to be_empty
end

# X25: the job checks access again when it runs — a user who can't see the fund then gets nothing
When('the Transactions download job runs for {word}') do |name|
  @fl_job_error = nil
  begin
    FundLedgerDayBookDownloadJob.new.perform(fund_id: @fund.id, filters: { "from" => "2026-03-31", "to" => "2026-06-30" }, user_id: fl_user(name).id)
  rescue StandardError => e
    @fl_job_error = e
  end
end

Then('the download job refused it') do
  expect(@fl_job_error).to be_a(ActiveRecord::RecordNotFound).or be_a(Pundit::NotAuthorizedError)
end

### Journal import from Excel (H26, H27, E71–E76, X26, X27) and the Ledger tab help (H28, E77) #############
# The file is built from the scenario's table (amounts in RUPEES, as a user types them in Excel) and run through the
# real pipeline: ImportUpload + ImportUploadJob (the model does not enqueue in test), as the other import features.

module FundLedgerImportWorld
  def fl_import_journals(name, table)
    tmp = Tempfile.new(["fl_journals", ".xlsx"])
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Journals") do |sheet|
      sheet.add_row ["Journal Ref*", "Date*", "Kind*", "Description*", "Account*", "Debit", "Credit"]
      table.hashes.each do |row|
        # Dates as real dates, amounts as numbers — what a user's sheet holds
        sheet.add_row [row["ref"], Date.parse(row["date"]), row["kind"], row["description"], row["account"],
                       row["debit"].presence&.to_d, row["credit"].presence&.to_d]
      end
    end
    package.serialize(tmp.path)
    user = fl_user(name)
    ApprovalMakerCache.reset
    @fl_upload = ImportUpload.create!(entity: @fund.entity, owner: @fund, import_type: "FundLedgerJournal", name: "Journals import",
                                      user_id: user.id, import_file: File.open(tmp.path))
    ImportUploadJob.perform_now(@fl_upload.id)
    @fl_upload.reload
  ensure
    tmp&.close
    tmp&.unlink
  end

  def fl_imported(ref)
    FundLedgerJournal.find_by(fund_id: @fund.id, import_ref: ref)
  end

  # The Results file's rows: { ref => [status texts] }
  def fl_import_results
    path = Rails.root.join("tmp/fl_import_results_#{SecureRandom.hex(4)}.xlsx")
    File.binwrite(path, @fl_upload.import_results.open(&:read))
    sheet = Roo::Spreadsheet.open(path.to_s)
    status_col = sheet.row(1).compact.size
    ((sheet.first_row + 1)..sheet.last_row).map { |r| sheet.row(r) }.group_by(&:first).transform_values { |rows| rows.map { |r| r[status_col].to_s } }
  ensure
    FileUtils.rm_f(path) if path
  end
end
World(FundLedgerImportWorld)

When('{word} imports journals:') do |name, table|
  fl_import_journals(name, table)
end

Then('the import has {int} failed row(s) of {int}') do |failed, total|
  expect([@fl_upload.failed_row_count, @fl_upload.total_rows_count]).to eq([failed, total]), @fl_upload.row_errors.inspect
end

# Lines in each account's natural sign, in lakh (as the other ledger steps)
Then('journal {string} was imported waiting for approval with lines:') do |ref, table|
  journal = fl_imported(ref)
  expect(journal).not_to be_nil, "no journal #{ref}: #{@fl_upload.row_errors.inspect}"
  expect(journal.status).to eq("submitted")
  expect(journal.import_upload_id).to eq(@fl_upload.id)
  lines = journal.lines.includes(:account).order(:id).map { |l| [l.account.name, fl_lakh(l.amount_cents)] }
  expect(lines).to eq(table.raw.drop(1).map { |account, lakh| [account, lakh.to_d] })
end

Then('journal {string} was not imported') do |ref|
  expect(fl_imported(ref)).to be_nil
end

# (A loop, not RSpec's all(): inside a step, all() is Capybara's element finder)
Then('every row of {string} in the Results file says {string}') do |ref, text|
  statuses = fl_import_results.fetch(ref)
  expect(statuses).not_to be_empty
  statuses.each { |status| expect(status).to include(text) }
end

Then('every row of {string} in the Results file says Success') do |ref|
  statuses = fl_import_results.fetch(ref)
  expect(statuses).not_to be_empty
  statuses.each { |status| expect(status).to eq("Success") }
end

Then('{word} is the preparer of journal {string}') do |name, ref|
  expect(fl_imported(ref).preparer_ids).to include(fl_user(name).id)
end

When('{word} approves journal {string}') do |name, ref|
  @fl_journal = fl_imported(ref)
  @fl_result = fl_request { FundLedgerJournalAction.approve(@fl_journal.reload, user: fl_user(name)) }
end

Then('approving was refused with {string}') do |text|
  expect(@fl_result.ok?).to be(false)
  expect(@fl_result.error).to include(text)
end

# E93: the voucher type an imported journal keeps (payment | receipt | journal | contra)
Then('journal {string} has the voucher type {string}') do |ref, kind|
  expect(fl_imported(ref)&.kind).to eq(kind)
end

Then('journal {string} is {string}') do |ref, status|
  expect(fl_imported(ref)&.status_label).to eq(status)
end

# X27: the upload's "Delete Imported Data" (normally behind ?debug) takes back only what isn't approved
When('the imported data of the upload is deleted') do
  ImportUploadDeleteAllJob.perform_now(@fl_upload.id, @meera.id)
end

Given('{word} may upload files') do |name|
  user = fl_user(name)
  user.permissions.set(:enable_import_uploads)
  user.save!
end

# E77: the button opens the standard upload page for this import type, with its help card and sample file
When('I click Import from Excel on the journals list') do
  visit fund_ledger_journals_path(fund_id: @fund.id)
  click_link "Import from Excel"
end

Then('I see the journal upload page with its help') do
  expect(page).to have_text("Upload : FundLedgerJournal")
  expect(page).to have_css("#fl_import_help", text: "Rows with the same Journal Ref become one journal")
  expect(page).to have_link("Sample upload format", href: "/sample_uploads/fund_ledger_journals.xlsx")
end

When('I open the journals of the upload') do
  visit fund_ledger_journals_path(fund_id: @fund.id, import_upload_id: @fl_upload.id)
end

Then('the journals list shows only the upload\'s {int} journal(s), marked Imported') do |count|
  expect(page).to have_css("#fl_journals_import_filter", text: "Journals imported from Journals import")
  expect(page).to have_css("#fl_journals_table tbody tr", count:)
  expect(page).to have_css("#fl_journals_table tbody tr .badge", text: "Imported", count:)
end

# H28: ⚙ Setup's help — the fixed recipes in the fund's own account names, and Rename beside Change
Then('Setup explains how CapHive fills {string}') do |account_name|
  expect(page).to have_css("#fl_how_btn[aria-label='How CapHive fills your accounts']")
  # The slideshow: one quarter in 13 steps, in the fund's own account names, each story step ending on a balanced strip
  expect(page).to have_css("#fl_story .carousel-item", count: 13, visible: :all)
  expect(page).to have_css("#fl_story_collection", text: "Investors pay", visible: :all)
  expect(page).to have_css("#fl_story_collection .fl-chip", text: account_name, visible: :all)
  expect(page).to have_css("#fl_story_valuation [data-balance-strip]", text: "Balanced", visible: :all)
  expect(page).to have_css("#fl_how_fixed", text: "Filled by CapHive", visible: :all)
  expect(page).to have_css("#fl_how_yours", text: "every other account", visible: :all)
end

Then('the {string} system account can be renamed from Setup') do |kind|
  rename = find("#fl_rename_#{kind}")
  account = FundLedgerSystemAccount.find_by!(fund_id: @fund.id, kind:).account
  expect(rename[:href]).to start_with(edit_financial_statement_account_path(account))
end

Then('the {string} system account form says it currently uses {string}') do |kind, account_name|
  visit edit_fund_ledger_system_account_path(kind, fund_id: @fund.id)
  expect(page).to have_css("#fl_system_account_current", text: "Currently: #{account_name}")
  expect(page).to have_css("#fl_system_account_current a", text: "Rename it")
end

When('I open the journals of an upload that isn\'t the firm\'s') do
  visit fund_ledger_journals_path(fund_id: @fund.id, import_upload_id: 999_999)
end

Then('the journals list shows no journals') do
  expect(page).to have_css("#fl_journals_import_missing", text: "That import wasn't found")
  expect(page).to have_css("#fl_journals_empty", text: "No journals from this import")
  expect(page).to have_no_css("#fl_journals_table")
end

### Splits and event warnings (features/funds/fund_ledger/splits.feature — H30–H35, E79–E85, X28) ###########

module FundLedgerSplitWorld
  def fl_new_account(name, type)
    FinancialStatementAccount.find_by(fund_id: @fund.id, name:) || begin
      account = FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name:, account_type: type)
      FinancialStatementSetup.new(@fund).place_account(account)
      account
    end
  end

  # A completed payment with its own net, Expense fees and JSON (fee audit, custom fields)
  def fl_payment(date, gross:, net:, expense: "0", json: {})
    payment = fl_distribution_payment(date, gross:)
    payment.update_columns(net_payable_cents: fl_cents(net), expense_with_fees_cents: fl_cents(expense), json_fields: json)
    payment
  end

  def fl_split(part, basis, name, account, value: nil)
    FundLedgerSplit.create!(fund: @fund, entity_id: @fund.entity_id, part:, basis:, name:, value:, account: fl_account(account))
  end

  def fl_ledger_transactions
    FundLedgerLegs.new(FundLedgerContext.new(@fund, fl_setting), account: nil, from: Date.new(2026, 4, 1), to: Date.new(2026, 6, 30)).transactions
  end
end
World(FundLedgerSplitWorld)

Given('the fund has an Other fees collected system account') do
  FundLedgerSystemAccount.create!(fund: @fund, entity_id: @fund.entity_id, kind: "other_fees", account: fl_new_account("Other fees collected", "liability"))
end

# The fee is kept as CapHive keeps it: other_fee on the remittance and its audit row; the investor pays it with the call
Given('Drawdown 3 also charged Other Fees {string} of {string}, paid with the call') do |fee_name, lakh|
  @fl_drawdown.update_columns(other_fee_cents: fl_cents(lakh), json_fields: { "other_fees_audit" => [[[fee_name, "2026-04-01", fl_cents(lakh).to_f]]] })
  fl_insert(CapitalRemittancePayment, entity_id: @fund.entity_id, fund_id: @fund.id, capital_remittance_id: @fl_drawdown.id,
                                      amount_cents: fl_cents(lakh), payment_date: Date.new(2026, 4, 15))
end

# E97: the call's Other Fees total, as CapHive's counter_culture roll-up keeps it (CapitalRemittanceCounters); the step
# above writes the remittance with update_columns, which skips the counters
Given('Drawdown 3\'s call totals its Other Fees as CapHive\'s counters do') do
  call = @fl_drawdown.capital_call
  # The ledger fixtures' calls carry only a due date; the call page also prints the call date, which real calls always have
  call.update_columns(other_fee_cents: call.capital_remittances.sum(:other_fee_cents), call_date: call.call_date || (call.due_date - 14))
end

When('I open Drawdown 3\'s capital call') do
  visit capital_call_path(@fl_drawdown.capital_call)
end

Then('the call\'s Other Fees show {string} of {string}') do |label, amount|
  # The Financials card sits on the call page's details tab, which needn't be the open one: read it whether shown or not
  box = find("#capital_call_other_fees_breakdown", visible: :all)
  line = box.all("div.d-flex", visible: :all).map { |row| row.text(:all).squish }.find { |text| text.include?(label) }
  expect(line).to include(amount)
end

# StockConverter's new row: the converted cost, dated on the original purchase, with a conversion date
Given('PortCo A\'s purchase is converted into {int} shares on {string}') do |quantity, date|
  original = PortfolioInvestment.find_by!(fund_id: @fund.id, investment_date: Date.new(2026, 5, 2))
  fl_insert(PortfolioInvestment, entity_id: @fund.entity_id, fund_id: @fund.id, portfolio_company_id: original.portfolio_company_id,
                                 aggregate_portfolio_investment_id: original.aggregate_portfolio_investment_id, investment_date: original.investment_date,
                                 quantity:, amount_cents: original.amount_cents, conversion_date: Date.parse(date), excused_folio_ids: [])
  original.update_columns(transfer_quantity: original.quantity)
end

Given('{string} is a {word} account of the fund') do |name, type|
  fl_new_account(name, type)
end

Given('a completed distribution payment on {string} of gross {string}, net {string}, keeping back {string} for the Expense fee {string}') do |date, gross, net, fee, fee_name|
  fl_payment(date, gross:, net:, expense: fee, json: { "ae_audit" => [[[fee_name, date, fl_cents(fee).to_f, "Expense"]]] })
end

Given('a completed distribution payment on {string} of gross {string}, net {string}, with {string} = {string}') do |date, gross, net, field, value|
  fl_payment(date, gross:, net:, json: { field => value })
end

Given('PortCo A paid a dividend of {string} on {string}') do |lakh, date|
  portco, aggregate = fl_portco("PortCo A")
  # The holding's own instrument (fl_portco)
  fl_insert(PortfolioCashflow, entity_id: @fund.entity_id, fund_id: @fund.id, portfolio_company_id: portco.id, aggregate_portfolio_investment_id: aggregate.id,
                               investment_instrument_id: aggregate.investment_instrument_id, amount_cents: fl_cents(lakh), payment_date: Date.parse(date), tag: "Actual")
end

When('Meera adds the split {string} by {word} {string} to {string}') do |part, basis, name, account|
  fl_split(part, basis, name, account)
end

When('Meera adds the split {string} by {string} = {string} to {string}') do |part, name, value, account|
  fl_split(part, "category", name, account, value:)
end

Then('the ledger transaction {string} appears once') do |label|
  expect(fl_ledger_transactions.count { |t| t.label == label }).to eq(1)
end

# | account | lakh | — every line of the transaction, in its natural sign
Then('the ledger transaction {string} has the lines:') do |label, table|
  txn = fl_ledger_transactions.find { |t| t.label == label }
  names = FinancialStatementAccount.where(fund_id: @fund.id).pluck(:id, :name).to_h
  shown = txn.lines.map { |line| [names[line.account_id], fl_lakh(line.amount_cents)] }
  expect(shown).to match_array(table.hashes.map { |row| [row["account"], row["lakh"].to_d] })
end

Then('the event {string} records {string}') do |event, account_name|
  expect(find("#fl_event_#{event}")).to have_text(account_name)
end

# fund-ledger-simplify K5: How CapHive records events, a pill under Accounts (the posting rules and the fund's splits)
When('I open How CapHive records events') do
  visit events_fund_ledger_setting_path(fund_id: @fund.id)
  expect(page).to have_css("#fl_events")
end

Then('How CapHive records events lists {string} as not recorded') do |text|
  expect(find("#fl_non_events")).to have_text(text)
end

# The line's Adjust button opens the split form ("Adjust: move part of a line to another account"); saving comes back
# to How CapHive records events
When('I add a split on {string} by fee {string} to {string}') do |part, name, account|
  click_link_or_button "fl_add_split_#{part}"
  expect(page).to have_css("#fl_split_help", text: "How an adjustment works")
  find("#fund_ledger_split_basis option[value='fee']").select_option
  fill_in "fund_ledger_split_name", with: name
  select account, from: "fund_ledger_split_financial_statement_account_id"
  click_on "fl_split_save"
  expect(page).to have_css("#fl_events")
end

# A line's adjustments are the rows right under it
Then('the line {string} lists the split {string}') do |part, text|
  split_row = find("#fl_event_part_#{part}").find(:xpath, "./following-sibling::tr[1]")
  expect(split_row).to have_text(text)
end

Then('the fund has no splits') do
  expect(FundLedgerSplit.where(fund_id: @fund.id).count).to eq(0)
end

### CFO review: continuity, support as locked, trial balance, Dr / Cr form (features/funds/fund_ledger/cfo_review.feature) ###

module FundLedgerReviewWorld
  def fl_trial_balance
    statement = @fs_statement.reload
    context = FundLedgerContext.for(@fund, start_date: statement.start_date, end_date: statement.end_date)
    FundLedgerTrialBalance.new(statement, context)
  end

  def fl_support
    FundLedgerLockSupportJob.document_for(@fs_statement.reload)
  end

  # The support file's workbook (downloaded from storage to a temp file)
  def fl_support_book
    @fl_support_book ||= begin
      file = Tempfile.new(["support", ".xlsx"], binmode: true)
      file.write(fl_support.file.read)
      file.flush
      Roo::Excelx.new(file.path)
    end
  end

  def fl_sheet_text(book, sheet)
    book.sheet(sheet).to_a.flatten.compact.map(&:to_s).join(" | ")
  end
end
World(FundLedgerReviewWorld)

# The Q1 records' April collection (95 on 15 Apr) is keyed in again, after Q1 was locked
When('the April collection is corrected to {string}') do |lakh|
  CapitalRemittancePayment.find_by!(capital_remittance_id: @fl_drawdown.id, payment_date: Date.new(2026, 4, 15))
                          .update_columns(amount_cents: fl_cents(lakh))
end

Then('the statement set check {string} says {string}') do |key, text|
  check = @fs_statement.reload.checks_list.find { |c| c["key"] == key }
  expect(check&.dig("note").to_s).to include(text), check.inspect
end

Then('the trial balance row {string} is opening {word} {string}, debits {string}, credits {string}, closing {word} {string}') do |name, opening_side, opening, debits, credits, closing_side, closing|
  row = fl_trial_balance.rows.find { |r| r.account.name == name }
  expect(row).not_to be_nil
  expect(fl_lakh(opening_side == "Dr" ? row.opening_dr : row.opening_cr)).to eq(opening.to_d)
  expect([fl_lakh(row.debits), fl_lakh(row.credits)]).to eq([debits.to_d, credits.to_d])
  expect(fl_lakh(closing_side == "Dr" ? row.closing_dr : row.closing_cr)).to eq(closing.to_d)
end

Then('every trial balance row reconciles with nothing not itemised') do
  rows = fl_trial_balance.rows
  expect(rows).not_to be_empty
  expect(rows.reject { |r| r.other_cents.abs < 1 }.map { |r| [r.account.name, fl_lakh(r.other_cents)] }).to eq([])
end

Then('the trial balance totals balance') do
  total = fl_trial_balance.totals
  expect([total.opening_dr, total.debits, total.closing_dr].map { |c| c.round(0) }).to eq([total.opening_cr, total.credits, total.closing_cr].map { |c| c.round(0) })
end

Then('the statements Excel has the sheets {string}') do |names|
  file = Tempfile.new(["fs", ".xlsx"], binmode: true)
  file.write(FinancialStatementXlsx.new(@fs_statement.reload).to_stream.read)
  file.flush
  sheets = Roo::Excelx.new(file.path).sheets
  expect(sheets).to include(*names.split(", "))
  expect(sheets).not_to include("Transactions")
end

Then('the statement set has its ledger support as locked') do
  expect(fl_support).not_to be_nil
  expect(fl_support.name).to start_with("Audit support as locked — Alpha AIF I — 01/04/2026 – 30/06/2026")
end

Then('the ledger support has the sheets {string}') do |names|
  expect(fl_support_book.sheets).to include(*names.split(", "))
end

Then('the ledger support\'s {word} sheet says {string}') do |sheet, text|
  expect(fl_sheet_text(fl_support_book, sheet)).to include(text)
end

Then('the ledger support\'s {word} sheet lists {string}') do |sheet, text|
  expect(fl_sheet_text(fl_support_book, sheet)).to include(text)
end

Then('the ledger support is in a folder with no access rights') do
  folder = fl_support.folder
  expect(folder.name).to eq("Ledger support")
  expect(folder.access_rights.count).to eq(0)
  expect(fl_support.access_rights.count).to eq(0)
end

Then('I see the Ledger support as locked button') do
  expect(page).to have_css("a#fs_support_btn:not(.disabled)", text: "Audit support as locked")
end

Then('the drill-down says its lines are today\'s') do
  expect(page).to have_css("#fl_legs_live_note", text: "worked out from today's records")
  expect(page).to have_css("#fl_legs_live_note a", text: "Audit support as locked")
end

# A non-JS post of the journal form: | account | debit | credit | (rupees, as typed)
When('I post a new journal with lines:') do |table|
  lines = table.hashes.each_with_index.to_h do |row, i|
    [i.to_s, { financial_statement_account_id: fl_account(row["account"]).id, debit: row["debit"], credit: row["credit"] }]
  end
  page.driver.submit :post, fund_ledger_journals_path,
                     { fund_ledger_journal: { fund_id: @fund.id, journal_date: "2026-06-10", kind: "payment", description: "Fee paid", lines_attributes: lines } }
  @fl_journal = FundLedgerJournal.where(fund_id: @fund.id).order(:id).last
  expect(@fl_journal).not_to be_nil
end

# Query budget (features/funds/fund_ledger/query_budget.feature): the SQL a page runs — cache hits and schema lookups
# excluded — must stay within the budget, whatever the fund's size
def fl_budget_path(name)
  case name
  when "Both sides of the first uploaded entry"
    entry = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil).where.not(entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE)
                        .order(:reporting_date, :id).first
    key = "entry:#{entry.entry_type}:#{entry.name}:#{entry.reporting_date.iso8601}"
    fund_ledger_transactions_path(fund_id: @fund.id, from: entry.reporting_date.iso8601, to: entry.reporting_date.iso8601, txn: key)
  when "the Transactions page for Professional fees"
    account = FinancialStatementAccount.find_by!(fund_id: @fund.id, name: "Professional fees")
    fund_ledger_transactions_path(fund_id: @fund.id, account_id: account.id, from: "2026-04-01", to: "2026-06-30")
  when "the Statements list"
    financial_statements_path(fund_id: @fund.id)
  else
    raise "No budget page named #{name}"
  end
end

Then('opening {string} runs at most {int} database queries') do |name, budget|
  path = fl_budget_path(name)
  count = 0
  counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { visit path }
  expect(page.status_code).to eq(200)
  expect(count).to be <= budget, "#{name}: #{count} queries, budget #{budget}"
end
