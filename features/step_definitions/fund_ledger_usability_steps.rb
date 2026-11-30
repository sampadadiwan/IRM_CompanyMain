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

Then("the system account row {string} is labelled {string}") do |kind, label|
  expect(find("#fl_system_account_#{kind} td", match: :first)).to have_text(label)
end

Then("the system account row {string} shows {string}") do |kind, text|
  expect(page).to have_css("#fl_system_account_#{kind}", text:)
end

# U3: the Fix link opens that step of the Setup wizard
Then("the blocker list names {string} with a Fix link to wizard step {string}") do |text, step|
  item = find("#fl_blockers li", text:)
  expect(item).to have_link("Fix", href: fund_ledger_setup_path(fund_id: @fund.id, step:))
  expect(page).to have_css("#fl_switch_on_disabled button[disabled]")
end

# U8: the journal form starts with "What happened?" (fund-ledger-simplify K6); a choice sets the voucher type and fills
# the two accounts in the fund's own names (the click waits for the lazily loaded Stimulus controller — StimulusReady)
When("I open a new journal voucher") do
  visit new_fund_ledger_journal_path(fund_id: @fund.id)
  expect(page).to have_css("#fl_choices")
end

When("I choose {string} under What happened?") do |key|
  find("#fl_choice_#{key}").click
end

Then("the voucher type is {string}") do |kind|
  expect(find("#fund_ledger_journal_kind").value).to eq(kind)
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

# U10: with the ledger on, ⚙ Setup's ledger card opens the setup answers (the wizard's last question), not Continue setup
Then("Setup has a button to review the setup answers") do
  expect(page).to have_no_css("#fl_continue_setup_btn")
  expect(page).to have_css("a#fl_open_setup[href='#{fund_ledger_setup_path(fund_id: @fund.id, step: FundLedgerSetupProgress::KEYS.last)}']")
end

Then("Close the period says {string}") do |text|
  expect(page).to have_css("#fl_close_periods", text:)
end
