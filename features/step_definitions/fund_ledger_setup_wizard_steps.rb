# Steps of features/funds/fund_ledger/setup_wizard.feature (W1–W11): the ledger Setup wizard, four questions. Uses FundLedgerWorld
# (fund_ledger_steps.rb) for @fund, fl_account, fl_named_fund, fl_setting.

When("I open the setup wizard") do
  visit fund_ledger_setup_path(fund_id: @fund.id)
end

When("I open the setup wizard of {string}") do |fund_name|
  visit fund_ledger_setup_path(fund_id: fl_named_fund(fund_name).id)
end

When("I open the setup wizard on step {string}") do |step|
  visit fund_ledger_setup_path(fund_id: @fund.id, step:)
end

Then("the setup wizard is on step {string}") do |step|
  expect(page).to have_css("#fl_setup_wizard[data-step='#{step}']")
end

# The question's main button (Save and continue, Send for approval…) — it submits the question's form
When("I save the step") do
  find("#fl_setup_next").click
end

# W6: question 3's Save draft — saves the dates and keeps any balances as a draft (nobody is told)
When("I save the step as a draft") do
  find("#fl_setup_opening_draft").click
end

When("I click {string} in the setup wizard") do |label|
  within("#fl_setup_wizard") { click_on label }
end

# W1: the template card's select and its button (posts to the Overview's apply_template, back to step 2)
When("I use the template {string} in the setup wizard") do |key|
  within("#fl_setup_template_form") do
    find("select#fl_setup_template option[value='#{key}']").select_option
    click_button "Use this template"
  end
end

# W2: the row's chosen account and its badge
Then("the system account {string} is suggested as {string} with {string}") do |kind, account_name, badge|
  select = find("select#fl_setup_sa_select_#{kind}")
  expect(select.find("option[selected]").text).to start_with(account_name)
  expect(page).to have_css("#fl_setup_sa_badge_#{kind}", text: badge)
end

# W3
When("I choose {string} for the system account {string}") do |_label, kind|
  find("select#fl_setup_sa_select_#{kind} option[value='new']").select_option
end

# W4: the row's "Owed" switch and its payable
When("I mark {string} as owed to {string} in the setup wizard") do |account_name, payable|
  account = fl_account(account_name)
  choose "fl_offset_owed_#{account.id}", allow_label_click: true
  find("select#fl_offset_payable_#{account.id} option", text: payable, match: :first).select_option
end

# W6: the financial-year list (by date) and the bank entry (by its label)
When("I choose the start date {string} and the bank entry {string} in the setup wizard") do |date, entry|
  find("select#fl_setup_start_date option[value='#{date}']").select_option
  find("select#fl_setup_bank_entry option", text: entry).select_option
end

Then("the ledger is set to start on {string}") do |date|
  expect(fl_setting.reload.go_live_date).to eq(Date.parse(date))
end

# W7: balances typed in rupees (the table is in lakh)
When("I type the opening balances in the setup wizard:") do |table|
  table.hashes.each do |row|
    find("#fl_opening_#{fl_account(row['account']).id}").fill_in(with: (row["lakh"].to_d * 100_000).to_i.to_s)
  end
end

Then("the opening balance line says {string}") do |text|
  expect(page).to have_css("#fl_setup_opening_balance", text:)
end

Then("the opening balance is waiting for approval") do
  opening = FundLedgerJournal.find_by!(fund_id: @fund.id, kind: "opening")
  expect(opening.status).to eq("submitted")
  expect(opening.journal_date).to eq(fl_setting.go_live_eve)
end

# W8: the draft opening balance (shared step) sent for approval — approvers are told, as from the journal page
Given("the opening balance is submitted for approval") do
  opening = FundLedgerJournal.find_by!(fund_id: @fund.id, kind: "opening")
  expect(FundLedgerJournalAction.submit(opening, user: @meera).ok?).to be(true)
end

Given("the waiting opening balance is approved") do
  FundLedgerJournal.find_by!(fund_id: @fund.id, kind: "opening").update_columns(status: "approved", approved_by_id: @ravi.id, approved_at: Time.current)
end

Then("the review lists {string}") do |text|
  expect(page).to have_css("#fl_setup_blockers", text:)
end

Then("Switch on is greyed out in the setup wizard") do
  expect(page).to have_css("#fl_setup_switch_on_disabled[disabled]")
  expect(page).to have_no_css("#fl_setup_switch_on")
end

Then("Switch on is offered in the setup wizard") do
  expect(page).to have_css("#fl_setup_switch_on")
end

# W9: ⚙ Setup's ledger card says how far setup is, and its button opens the next question
Then("Setup says {string}") do |text|
  expect(page).to have_css("#fl_status", text:)
end

When("I click {string} on Setup") do |label|
  within("#fl_status") { click_on label }
end

# W3: the system account points at a newly created account of that type and name
Then("the {string} system account is a new {string} account {string}") do |kind, type, name|
  account = FundLedgerSystemAccount.find_by!(fund_id: @fund.id, kind:).account
  expect([account.name, account.account_type]).to eq([name, type])
end
