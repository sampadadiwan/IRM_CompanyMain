# Receipts, charges and the receipts file (features/funds/debt/loan_collections.feature). Loans come from
# loan_sample_steps.rb; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
module LoanReceiptSteps
  def lr_open(borrower = nil)
    visit(loan_path(borrower ? ln_loan_of(borrower) : ln_loan))
    find("#record_receipt").click
    find("#loan_receipt_modal.show #loan_receipt_form")
    lr_settled
  end

  # The split is redrawn a moment after typing stops
  def lr_settled
    page.driver.with_playwright_page { |pw| pw.wait_for_load_state(state: "networkidle") }
    expect(page).to have_css("#receipt_preview, #receipt_errors")
  end

  def lr_save(notice = "Receipt recorded.")
    find("#save_receipt").click
    expect(page).to have_content(notice)
  end

  def lr_holding = ln_loan.aggregate_portfolio_investment

  def lr_income = PortfolioCashflow.where(aggregate_portfolio_investment_id: lr_holding.id)

  def lr_received = LoanReceipt.live.where(kind: "received")

  def lr_file(table)
    path = Rails.root.join("tmp/loan_receipts_#{ENV.fetch('TEST_ENV_NUMBER', 0)}_#{SecureRandom.hex(4)}.xlsx")
    Axlsx::Package.new do |package|
      package.workbook.add_worksheet(name: "Receipts") do |sheet|
        sheet.add_row table.headers
        table.rows.each { |row| sheet.add_row row, types: :string }
      end
      package.serialize(path.to_s)
    end
    # Removed after the scenario, with the payment lists
    (@ln_files ||= []) << path
    path
  end
end
World(LoanReceiptSteps)

# ---------- Record receipt ----------

When('I open Record receipt for {}') { |borrower| lr_open(borrower) }

Then('the receipt form is filled with {int}') { |amount| expect(find("#loan_receipt_cash").value.to_d).to eq(amount) }

When('I enter cash {int} and TDS {int}') do |cash, tax|
  fill_in("loan_receipt_cash", with: cash)
  fill_in("loan_receipt_tax", with: tax)
end

When('I enter the bank reference {string}') { |reference| fill_in("loan_receipt_reference", with: reference) }

When('I choose {string} for the extra') { |label| within("#receipt_excess") { choose(label) } }

Then('the receipt preview says {string}') { |text| expect(page).to have_css("#receipt_preview", text:) }

When('I untick every payment') do
  all("#choose_payments input[type=checkbox]:checked").each { |box| uncheck(box[:id]) }
  expect(page).to have_no_css("#choose_payments input[type=checkbox]:checked")
end

When('I save the receipt') { lr_save }

When('I record a receipt of {int} against the payment due {string}') do |amount, date|
  lr_open
  fill_in("loan_receipt_cash", with: amount)
  find("#choose_payments summary").click unless page.has_css?("#choose_payments[open]", wait: 0)
  within("#choose_payments") { find("label", text: /\A#{date}/).click }
  # The split names that payment before it is saved
  expect(page).to have_css("#receipt_split tbody tr", count: 1, text: date)
  lr_save
end

When('I record a receipt of {int} for {}') do |amount, borrower|
  lr_open(borrower)
  fill_in("loan_receipt_cash", with: amount)
  lr_save
end

When('I try to record a receipt of {int} on {string}') do |amount, date|
  lr_open
  ln_set_date("loan_receipt_received_on", date)
  fill_in("loan_receipt_cash", with: amount)
  find("#save_receipt").click
end

Then('the receipt is refused with {string}') { |message| expect(page).to have_css("#receipt_errors li", text: message) }

# A double click sends the same form twice, with the same token (E28)
When('I send the same receipt of {int} twice') do |amount|
  lr_open
  token = find("#loan_receipt_form input[name='loan_receipt[client_token]']", visible: :all).value
  2.times { browser_submit("post", loan_loan_receipts_path(ln_loan), { loan_receipt: { client_token: token, received_on: "2027-03-31", cash: amount } }) }
end

When('I send a receipt and a charge by direct request') do
  browser_submit("post", loan_loan_receipts_path(ln_loan), { loan_receipt: { client_token: SecureRandom.uuid, received_on: "2027-03-31", cash: 100 } })
  expect(page).to have_content("Access Denied")
  browser_submit("post", loan_loan_charges_path(ln_loan), { loan_charge: { charge_type: "other_fee", amount: 100, due_on: "2027-03-31", charge_reason: "Fee", client_token: SecureRandom.uuid } })
  expect(page).to have_content("Access Denied")
  visit(new_fund_loan_receipt_upload_path(@fund))
  expect(page).to have_no_css("#loan_receipt_upload")
end

Then(/^(\d+) receipts? (?:is|are) recorded$/) { |count| expect(lr_received.count).to eq(count.to_i) }

Then('Record receipt is no longer offered') { expect(page).to have_no_css("#record_receipt") }

Then('I am offered Record receipt') { expect(page).to have_css("#record_receipt") }

# ---------- What a receipt did ----------

Then('the receipts list shows TDS {string}') { |amount| expect(ln_rows("loan_receipts").last["TDS withheld"]).to eq(amount) }

Then('the receipts list shows income {string}') { |text| expect(ln_rows("loan_receipts").last["Income"]).to include(text) }

Then('the receipts list shows it as reversed, {string}') do |reason|
  expect(page).to have_css("#loan_receipts tbody tr", text: /Reversed.*#{Regexp.escape(reason)}/m)
end

Then('the loan made income of {int} tagged Actual') do |amount|
  expect(lr_income.pluck(:tag).uniq).to eq(["Actual"])
  expect(lr_income.sum(:amount_cents).to_i).to eq(amount * 100)
  # The holding's own total follows
  expect(lr_holding.reload.portfolio_income_cents.to_i).to eq(amount * 100)
end

Then('the loan made no income') do
  expect(lr_income.count).to eq(0)
  expect(lr_holding.reload.portfolio_income_cents.to_i).to eq(0)
end

Then('nothing is overdue on the loan') do
  expect(page).to have_css("#loan_position .card", text: /₹0\.00\s*Overdue/)
  expect(ln_loan.oldest_unpaid_on).to be_nil
end

Then('the loan says {string}') { |text| expect(page).to have_css("#loan_next_step", text:) }

Then('{string} has nothing overdue') { |borrower| expect(ln_loan_of(borrower).overdue_cents).to eq(0) }

Then('{string} has {int} overdue') { |borrower, amount| expect(ln_loan_of(borrower).overdue_cents).to eq(amount * 100) }

Then('the holding has units for {int}') do |amount|
  units = amount * 100 / LoanDrawRecorder::UNIT_CENTS[ln_loan.currency]
  holding = lr_holding.reload
  expect(holding.quantity.to_d).to be_within(0.001).of(units)
  expect(holding.portfolio_investments.buys.sum(:net_quantity).to_d).to be_within(0.001).of(units)
end

Then('the holding has a realised gain of {int}') { |amount| expect(lr_holding.reload.gain_cents.to_i).to eq(amount * 100) }

Then('the holding has no realised gain') { expect(lr_holding.reload.gain_cents.to_i).to eq(0) }

# ---------- On account ----------

Then('the loan offers {string} on account for the next payment') do |amount|
  expect(page).to have_css("#on_account", text: amount)
  expect(page).to have_css("#use_on_account")
end

When('I use the money on account') do
  ln_visit
  find("#use_on_account").click
  find("#loan_receipt_modal.show #loan_receipt_apply")
  lr_settled
  lr_save("Money on account used.")
end

Then('nothing is left on account') do
  expect(page).to have_no_css("#on_account")
  expect(ln_loan.on_account_cents).to eq(0)
end

# ---------- Reverse ----------

def lr_reverse(receipt, reason)
  ln_visit
  within("#loan_receipt_#{receipt.id}") { click_on("Reverse") }
  within("#reverse_loan_receipt_#{receipt.id}.show") do
    fill_in("reversal_reason_#{receipt.id}", with: reason)
    click_on("Reverse receipt")
  end
end

When('I reverse the last receipt, because {string}') do |reason|
  lr_reverse(ln_loan.loan_receipts.live.last, reason)
  expect(page).to have_content("Receipt reversed.")
end

When('I try to reverse the receipt of {string}') do |date|
  lr_reverse(ln_loan.loan_receipts.live.find_by!(received_on: Date.strptime(date, "%d/%m/%Y")), "Wrong loan")
end

Then('the reversal is refused with {string}') { |message| expect(page).to have_css("#reverse_errors li", text: message) }

# ---------- Charges ----------

When('I open Add a charge') do
  ln_visit
  find("#loan_actions").click
  find("#add_charge").click
  find("#loan_charge_modal.show #loan_charge_form")
end

Then('the suggested charge is {string}, worked out as {string}') do |amount, working|
  expect(page).to have_css("#penal_working", text: "Suggested: #{amount}")
  expect(page).to have_css("#penal_working", text: working)
end

When('I add the charge, because {string}') do |reason|
  fill_in("loan_charge_charge_reason", with: reason)
  find("#save_charge").click
  expect(page).to have_content("Charge added.")
end

When('I add a {string} charge of {int} due {string}, because {string}') do |type, amount, date, reason|
  select(type, from: "loan_charge_charge_type")
  expect(page).to have_no_css("#penal_working")
  ln_set_date("loan_charge_due_on", date)
  fill_in("loan_charge_amount", with: amount)
  fill_in("loan_charge_charge_reason", with: reason)
  find("#save_charge").click
  expect(page).to have_content("Charge added.")
end

When('I press Add charge') { find("#save_charge").click }

Then('the charge is refused with {string}') { |message| expect(page).to have_css("#charge_errors li", text: message) }

def lr_cancel_charge(reason)
  due = ln_loan.loan_dues.where(kind: "charge").last
  within("#loan_due_#{due.id}") { click_on("Cancel charge") }
  within("#cancel_loan_due_#{due.id}.show") do
    fill_in("cancel_reason_#{due.id}", with: reason)
    click_on("Cancel charge")
  end
end

When('I cancel the charge, because {string}') do |reason|
  lr_cancel_charge(reason)
  expect(page).to have_content("Charge cancelled.")
end

Then('the payments have no charge') do
  ln_visit
  expect(page).to have_css("#loan_dues")
  expect(page).to have_no_css("#loan_dues .badge", text: "Charge")
end

# The page stays open while someone else records a receipt (X24)
When('I open a second tab on the loan') { ln_visit }

When('{int} of the charge is received meanwhile') do |amount|
  due = ln_loan.loan_dues.where(kind: "charge").last
  ln_ok(LoanReceiptPoster.call(ln_loan, { received_on: Time.zone.today, cash_cents: amount * 100, tax_cents: 0, due_ids: [due.id], client_token: SecureRandom.uuid }, user: @rahul))
end

When('I cancel the charge there, because {string}') { |reason| lr_cancel_charge(reason) }

Then('the cancellation is refused with {string}') { |message| expect(page).to have_css("#cancel_errors li", text: message) }

# ---------- The receipts file ----------

When('I upload these receipts:') do |table|
  visit(loan_path(ln_loan))
  find("#loan_actions").click
  click_on("Upload receipts")
  attach_file("receipts_file", lr_file(table).to_s)
  find("#check_receipts").click
end

Then('the upload shows row {int} paying {string}') do |number, text|
  expect(page).to have_css("#upload_preview tbody tr", text: /\A#{number}\b.*#{Regexp.escape(text)}/m)
end

When('I save the uploaded receipts') do
  find("#save_receipts").click
  expect(page).to have_content("receipts saved.")
end

Then('the receipts file is refused with {string}') { |message| expect(page).to have_css("#upload_errors li", text: message) }

# ---------- What a receipt made is view-only on the investment screens (X20) ----------

When('I open the income the receipt made') { visit portfolio_cashflow_path(lr_income.last) }

Then('the income offers no Edit or Delete, and links to the loan') do
  expect(page).to have_no_css("a[href='#{edit_portfolio_cashflow_path(lr_income.last)}'], .deleteButton")
  expect(page).to have_css("#loan_income_note a[href='#{loan_path(ln_loan)}']", text: "Open loan")
end

When('I try to edit and delete the income by direct request') do
  row = lr_income.last
  browser_submit("patch", portfolio_cashflow_path(row), { portfolio_cashflow: { amount: 5 } })
  expect(page).to have_content("Access Denied")
  browser_submit("delete", portfolio_cashflow_path(row))
  expect(page).to have_content("Access Denied")
end

When("I open the income list of the loan's holding") { visit portfolio_cashflows_path(aggregate_portfolio_investment_id: lr_holding.id) }

Then('the list shows a lock that explains it, and no Edit') do
  lock = find("tr#portfolio_cashflow_#{lr_income.last.id} .loan-made-row")
  expect(lock[:title].presence || lock["data-bs-original-title"]).to include("Open it to see why, and how to change it")
  expect(page).to have_no_css("a[href='#{edit_portfolio_cashflow_path(lr_income.last)}']")
end

def lr_sale = lr_holding.portfolio_investments.sells.last

When('I open the sale the receipt made') { visit portfolio_investment_path(lr_sale) }

Then('the sale offers no Edit or Delete, and links to the loan') do
  %w[edit delete].each { |action| expect(page).to have_no_css("#portfolio_investment_#{action}_btn", visible: :all) }
  expect(page).to have_css("#loan_sale_note a[href='#{loan_path(ln_loan)}']", text: "Open loan")
end

When('I try to delete the sale by direct request') do
  browser_submit("delete", portfolio_investment_path(lr_sale))
  expect(page).to have_content("Access Denied")
end

def lr_open_investment_form(quantity)
  holding = lr_holding
  visit new_portfolio_investment_path(portfolio_investment: { entity_id: holding.entity_id, fund_id: holding.fund_id, portfolio_company_id: holding.portfolio_company_id,
                                                              investment_instrument_id: holding.investment_instrument_id, quantity:, ex_expenses_base_amount: 100_000 })
end

When("I start a sale of the loan's holding on the investment form") { lr_open_investment_form(-1000) }
When("I start a purchase of the loan's holding on the investment form") { lr_open_investment_form(1000) }

When('I press Save on the investment form') { click_on("Save") }

# The import's own row reader, as ImportUploadJob calls it for each line of the file
def lr_import_row(quantity)
  upload = ImportUpload.new(entity: @fund.entity, owner: @fund, user: @meera, import_type: "PortfolioInvestment", name: "Entries")
  row = { "Fund" => @fund.name, "Portfolio Company Name" => ln_loan.borrower_name, "Investment Date" => Date.new(2027, 3, 1), "Amount (Excluding Expenses)" => 100_000, "Quantity" => quantity,
          "Instrument" => ln_loan.investment_instrument.name, "Currency" => "INR", "Investment Domicile" => "Domestic", "Proforma" => "No" }
  @lr_import_error = nil
  ImportPortfolioInvestment.new.save_row(row, upload, [], {})
rescue StandardError => e
  @lr_import_error = e.message
end

When("a sale of the loan's holding is imported") { lr_import_row(-1000) }
When("a purchase of the loan's holding is imported") { lr_import_row(1000) }

Then('the import row is refused, naming Record draw') { expect(@lr_import_error).to eq(LoanMadeRows::PURCHASE_REFUSED) }

Then('the import row is refused with the same explanation') { expect(@lr_import_error).to eq(LoanMadeRows::SALE_REFUSED) }

# A purchase typed by hand on the loan's holding stays editable, but not into a sale
When("I type a purchase on the loan's holding, then edit it into a sale") do
  holding = lr_holding
  purchase = PortfolioInvestment.new(entity_id: holding.entity_id, fund_id: holding.fund_id, portfolio_company_id: holding.portfolio_company_id, investment_instrument_id: holding.investment_instrument_id,
                                     investment_date: Date.new(2027, 3, 1), quantity: 1000, ex_expenses_base_amount: 100_000)
  expect(PortfolioInvestmentCreate.call(portfolio_investment: purchase)).to be_success
  browser_submit("patch", portfolio_investment_path(purchase), { portfolio_investment: { quantity: -1000 } })
  expect(page).to have_content("so a sale can't be recorded here")
  expect(purchase.reload.quantity.to_i).to eq(1000)
end

When('Loans are switched off for the fund') do
  @fund.features.unset(:enable_loans)
  @fund.save!
end

When("I convert the loan's purchase by direct request") do
  purchase = ln_loan.loan_draws.last.portfolio_investment
  browser_submit("post", stock_conversions_path, { stock_conversion: { from_portfolio_investment_id: purchase.id, to_instrument_id: purchase.investment_instrument_id, from_quantity: 10, to_quantity: 10, conversion_date: "2027-03-31" } })
  expect(page).to have_content("Access Denied")
end

Then('the purchase has no Edit or Delete') do
  %w[edit delete].each { |action| expect(page).to have_no_css("#portfolio_investment_#{action}_btn", visible: :all) }
end

# ---------- The other ways a loan and its holding could be pulled apart (X20) ----------

When('I convert another investment of the fund into the loan by direct request') do
  ln_hold(@fund, "Zephyr Mills", "Preference shares", 1_000_000)
  other = PortfolioInvestment.where(fund_id: @fund.id, portfolio_company_name: "Zephyr Mills").last
  browser_submit("post", stock_conversions_path, { stock_conversion: { from_portfolio_investment_id: other.id, to_instrument_id: ln_loan.investment_instrument_id, from_quantity: 10, to_quantity: 10,
                                                                       conversion_date: "2027-03-31", confirm_cross_company: "1" } })
end

When("I open the loan's instrument") { visit investment_instrument_path(ln_loan.investment_instrument) }
When("I open the loan's borrower") { visit investor_path(ln_loan.portfolio_company) }

Then('Delete is greyed out, and its tooltip says why') do
  blocked = find("#instrument_delete_blocked, #investor_delete_blocked")
  expect(blocked[:title].presence || blocked["data-bs-original-title"]).to eq(LoanMadeRows::DELETE_REFUSED)
  expect(blocked).to have_button("Delete", disabled: true)
end

When('I try to delete the instrument and the borrower by direct request') do
  [investment_instrument_path(ln_loan.investment_instrument), investor_path(ln_loan.portfolio_company)].each do |path|
    browser_submit("delete", path)
    expect(page).to have_content("It can't be deleted while a loan uses it")
  end
end

When('I open New Stock Adjustment for the borrower') { visit new_stock_adjustment_path(portfolio_company_id: ln_loan.portfolio_company_id) }

When("I try to split the loan's instrument by direct request") do
  browser_submit("post", stock_adjustments_path, { stock_adjustment: { portfolio_company_id: ln_loan.portfolio_company_id, investment_instrument_id: ln_loan.investment_instrument_id, adjustment: 2 } })
end

Given('the firm has a duplicate stakeholder {string}') { |name| @lr_duplicate = ln_borrower(name) }

When('I open the stakeholder merge page') { visit merge_investors_path }

Then("the borrower can't be chosen as the defunct one, and the tooltip says why") do
  expect(page).to have_css("select[name='old_investor_id'] option[disabled][value='#{ln_loan.portfolio_company_id}']", visible: :all)
  expect(page).to have_no_css("select[name='new_investor_id'] option[disabled]", visible: :all)
  tip = find_by_id("merge_loan_tip")
  expect(tip[:title].presence || tip["data-bs-original-title"]).to include("Choose it under Merge into Investor instead")
end

When('I try to merge the borrower away by direct request') do
  browser_submit("post", merge_investors_path, { old_investor_id: ln_loan.portfolio_company_id, new_investor_id: @lr_duplicate.id })
end

When('{string} is merged into the borrower') do |name|
  Investor.merge(Investor.find_by!(investor_name: name), ln_loan.portfolio_company)
  expect(@lr_duplicate.reload.investor_name).to include("Defunct")
end
