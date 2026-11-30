# Steps of features/funds/fund_ledger/close_period.feature (H40, H41, E94): Close the period (fund-ledger-simplify K1 / K2),
# and of the Setup-page scenarios (E95). Uses FundLedgerWorld (fund_ledger_steps.rb) for @fund, fl_cents.

# The Q1 FY27 records upload the bank statement balance ("Cash In Hand · Cash In Hand", a running total) for 30 Jun; move
# it to another date and amount
Given('the bank statement balance upload is {string} on {string}') do |lakh, date|
  entry = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, entry_type: "Cash In Hand", name: "Cash In Hand").order(:id).last
  entry.update_columns(reporting_date: Date.parse(date), amount_cents: fl_cents(lakh))
end

# Step 3, laid out as a bank reconciliation statement
Then('the bank reconciliation shows the books at {string} and the bank at {string}') do |books, bank|
  expect(page).to have_css("#fl_close_bank_rec #fl_close_rec_books", text: books)
  expect(page).to have_css("#fl_close_bank_rec #fl_close_rec_bank", text: bank)
end

# "Add: payment not yet in the bank statement · <date> <what>" with its amount
Then('the bank reconciliation adds the payment of {string} for {string}') do |date, amount|
  row = find("#fl_close_bank_rec tbody tr", text: "Add: payment not yet in the bank statement · #{date}", match: :first)
  expect(row).to have_text(amount)
end

Then('the bank reconciliation has no unexplained difference') do
  expect(page).to have_css("#fl_close_bank_rec")
  expect(page).to have_no_css("#fl_close_rec_unexplained")
end

Then('the bank reconciliation shows an unexplained difference of {string}') do |amount|
  expect(page).to have_css("#fl_close_rec_unexplained", text: "not explained by any line")
  expect(page).to have_css("#fl_close_rec_unexplained", text: amount)
end

Then('the bank reconciliation step agrees') do
  expect(page).to have_css("#fl_close_bank", text: "Agrees")
  expect(page).to have_no_css("#fl_close_bank_rec")
end

# Step 6: the reason box appears only when a warning asks why (the bank, or a ledger reason warning)
Then('Lock asks why the bank differs') do
  within("#fl_close_lock_form") do
    expect(page).to have_text("Why does the bank differ?")
    expect(page).to have_css("#fl_close_lock_reason")
  end
end

Then('Lock asks for no reason') do
  expect(page).to have_no_css("#fl_close_lock_reason")
  expect(page).to have_css("#fl_close_locked #fl_close_lock")
end

# E98: approved in the period, its payment completed only after it — the ledger counts it on the payment date
Given('a distribution of gross {string} approved on {string} whose payment is completed on {string}') do |gross, approved_on, paid_on|
  fl_distribution_payment(paid_on, gross:)
  CapitalDistribution.where(fund_id: @fund.id, title: "Distribution #{paid_on}")
                     .update_all(approved: true, distribution_date: Date.parse(approved_on), title: "Distribution #{approved_on}")
end

# Step 1 stays done (one line) and carries the reminder: the amount, the distribution linked, the full sentence as its tooltip
Then('step 1 reminds that {string} was declared but not yet paid, linking {string}') do |amount, title|
  expect(page).to have_css("#fl_close_recorded[data-step-open='false']")
  reminder = find("#fl_close_declared_unpaid")
  expect(reminder).to have_text("#{amount} declared, not yet paid")
  expect(reminder).to have_link(title, href: capital_distribution_path(CapitalDistribution.find_by!(fund_id: @fund.id, title:)))
  expect(reminder["title"]).to include("Declared but not yet paid: #{amount} across 1 payment", "they count on their payment dates")
end

# E95: ⚙ Setup — every fund's settings, and the ledger's state where the entity offers it
Then('I am on the ledger Setup') do
  expect(page).to have_current_path(setup_home_financial_statements_path(fund_id: @fund.id))
  expect(page).to have_css("#fs_setup_intro")
end

Then('Setup lists the layouts and the statement settings') do
  expect(page).to have_css("#fs_setup_layouts a[href='#{financial_statement_definitions_path(fund_id: @fund.id)}']")
  expect(page).to have_css("#fs_setup_statement_settings a[href='#{edit_financial_statement_setting_path(@fund.financial_statement_setting)}']")
end
