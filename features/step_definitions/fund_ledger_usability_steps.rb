# Steps of features/funds/fund_ledger/usability.feature (U1–U10): market terms, the Overview, quick fill, day book
# periods. Uses FundLedgerWorld (fund_ledger_steps.rb) for @fund, fl_account, fl_setting.

# U2: the deployment's locale is read on every call (FundLedgerTerms.locale), so a scenario can switch it;
# the @us_terms hook below puts it back
Before("@us_terms") { @fl_app_locale_was = ENV.fetch("APP_LOCALE", nil) }
After("@us_terms") { @fl_app_locale_was.nil? ? ENV.delete("APP_LOCALE") : ENV["APP_LOCALE"] = @fl_app_locale_was }

Given("the site uses US terms") do
  ENV["APP_LOCALE"] = "en-US"
end

Given("the ledger start date is not set") do
  fl_setting.update_columns(go_live_date: nil)
end

Then("the ledger sub-nav shows {string}") do |names|
  labels = all("#fl_subnav .nav-link").map { |link| link.text.gsub(/\s+\d+\z/, "").strip }
  expect(labels).to eq(names.split(", "))
end

Then("the system account row {string} is labelled {string}") do |kind, label|
  expect(find("#fl_system_account_#{kind} td", match: :first)).to have_text(label)
end

Then("the system account row {string} shows {string}") do |kind, text|
  expect(page).to have_css("#fl_system_account_#{kind}", text:)
end

# U3
Then("the blocker list names {string} with a Fix link to {string}") do |text, href|
  item = find("#fl_blockers li", text:)
  expect(item).to have_link("Fix", href:)
  expect(page).to have_css("#fl_switch_on_disabled button[disabled]")
end

# U4
When("I click Create all system accounts") do
  find("#fl_create_all_system_accounts").click
end

Then("the {string} system account is the existing account {string}") do |kind, name|
  expect(FundLedgerSystemAccount.find_by!(fund_id: @fund.id, kind:).account).to eq(fl_account(name))
  expect(FinancialStatementAccount.where(fund_id: @fund.id, name:).count).to eq(1)
end

Then("the {string} system account is a new {string} account {string}") do |kind, type, name|
  account = FundLedgerSystemAccount.find_by!(fund_id: @fund.id, kind:).account
  expect([account.name, account.account_type]).to eq([name, type])
end

# U5 / U6: the popup's form is in the page (rack_test doesn't need the modal opened)
When("I click {string} in the offset accounts popup") do |button|
  within("#fl_offsets_form") { click_button button }
end

When("I choose {string} as the offset account of {string} and save") do |target, account_name|
  within("#fl_offsets_form") do
    # Options read "Name (type)"
    find("select#fl_offset_#{fl_account(account_name).id}").find("option", text: /\A#{Regexp.escape(target)} \(/).select_option
    click_button "Save"
  end
end

Then("{string} of {string} has no offset account") do |account_name, fund_name|
  account = FinancialStatementAccount.find_by!(fund_id: fl_named_fund(fund_name).id, name: account_name)
  expect(account.ledger_setting&.settles_against_account_id).to be_nil
end

# U7
Then("Enter opening balance is greyed out") do
  expect(page).to have_css("#fl_new_opening_disabled button[disabled]", text: "Enter opening balance")
  expect(page).to have_no_css("a#fl_new_opening")
end

# U8
When("I open a new journal voucher") do
  visit new_fund_ledger_journal_path(fund_id: @fund.id)
  expect(page).to have_css("#fl_presets")
end

When("I click Quick fill {string}") do |label|
  within("#fl_presets") { click_button label }
end

When("I type {string} in the first line's Debit") do |amount|
  all("#fl_lines tbody tr").reject { |row| row[:hidden] }.first.find("input[data-fl-side='debit']").fill_in(with: amount)
end

Then("the second line's Credit is {string}") do |amount|
  row = all("#fl_lines tbody tr").reject { |r| r[:hidden] }[1]
  expect(row.find("input[data-fl-side='credit']").value).to eq(amount)
end

Then("the description is {string}") do |text|
  expect(find("#fund_ledger_journal_description").value).to eq(text)
end

Then("the effect line names {string} and {string}") do |first, second|
  expect(page).to have_css("#fl_effect_line", text: first)
  expect(page).to have_css("#fl_effect_line", text: second)
end

# U9
When("I click the Day book period {string}") do |label|
  within("#fl_txn_presets") { click_link label }
end

Then("the Day book shows from the financial year start to today") do
  today = Time.zone.today
  start = @fund.financial_statement_setting.fiscal_year_start(today)
  expect(find("#fl_txn_preset_year")[:class]).to include("btn-primary")
  uri = URI.parse(page.current_url)
  query = Rack::Utils.parse_query(uri.query)
  expect([query["from"], query["to"]]).to eq([[start, fl_setting.go_live_eve].max.iso8601, today.iso8601])
end

# U10
# Setup never folds, even when done (user decision 2026-11-13)
Then("the setup card is open") do
  expect(page).to have_css("#fl_setup_steps #fl_setup_opening")
  expect(page).to have_no_css("#fl_setup_steps.collapse", visible: :all)
  expect(page).to have_no_css("#fl_setup_toggle")
end

Then("the period card says {string}") do |text|
  expect(page).to have_css("#fl_period", text:)
end
