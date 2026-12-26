# The Income tab of a loan (features/funds/debt/loan_income.feature). Setup writes receipts as the matcher splits them;
# every When drives the real screen.
# Worked examples H30, H31: openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
module LoanIncomeSteps
  # A receipt matched to the oldest payments due by its date
  def li_receive(cash, date, tax: 0)
    loan = ln_loan
    on = Date.parse(date)
    receipt = loan.loan_receipts.create!(entity_id: loan.entity_id, received_on: on, cash_cents: cash * 100, tax_cents: tax * 100, client_token: SecureRandom.uuid, user: @meera)
    dues = LoanReceiptMatcher.payable(loan.loan_dues.live.reload.to_a, on:)
    result = LoanReceiptMatcher.call(dues, receipt.gross_cents)
    result.matches.each do |m|
      receipt.loan_receipt_matches.create!(entity_id: loan.entity_id, loan_due: m.due, fee_cents: m.fee, interest_cents: m.interest, principal_cents: m.principal)
      m.due.settle!
    end
    receipt.update!(on_account_cents: result.excess)
    LoanPositionRefresher.call(loan)
    receipt
  end

  # Heading without its sign: "+ Interest earned" is "Interest earned"
  def li_rows
    expect(page).to have_css("#loan_income tbody tr")
    headers = all("#loan_income thead th").map { |th| th.text.strip.sub(/\A[+−=] /, "") }
    all("#loan_income tbody tr, #loan_income tfoot tr").to_h do |tr|
      cells = tr.all("td").map { |td| td.text.squish }
      [cells.first[/\A(Total|\w{3} \d{4})/], headers.zip(cells).to_h]
    end
  end

  # The first amount in a cell, as a number; a dash is nothing
  def li_amount(cell) = cell[/-?[₹$][\d,.]+/].to_s.delete("₹$,").to_d

  def li_moves(id) = all("##{id} tr", minimum: 1).map { |tr| tr.all("td").last.text.strip }
end
World(LoanIncomeSteps)

Given('the borrower paid {int} on {string}') { |cash, date| li_receive(cash, date) }

Given('the borrower paid {int} and withheld {int} on {string}') { |cash, tax, date| li_receive(cash, date, tax:) }

# The original is marked reversed and a second row points back at it, as the design says
Given("the borrower's payment of {int} on {string} was reversed") do |cash, date|
  receipt = li_receive(cash, date)
  receipt.update!(reversed_at: Time.current)
  LoanReceipt.create!(entity_id: receipt.entity_id, loan: receipt.loan, kind: "reversal", reversal_of: receipt, reversal_reason: "Wrong loan",
                      received_on: receipt.received_on, cash_cents: receipt.cash_cents, client_token: SecureRandom.uuid, user: @meera)
  receipt.loan_receipt_matches.each { |m| m.loan_due.settle! }
  LoanPositionRefresher.call(ln_loan)
end

Given('{string} has the approved loan of {int} from {string} to {string} at {int} plus {int} PIK') do |borrower, amount, from, to, rate, pik|
  ln_make_loan(borrower, "PIK loan", amount:, from:, to:, interest: ln_fixed(rate).merge(pik_rate_pct: pik.to_s), stage: "approved")
end

Given('{string} has the approved loan of {int} from {string} to {string} at {int}, paid on working days') do |borrower, amount, from, to, rate|
  ln_make_loan(borrower, "Weekday loan", amount:, from:, to:, interest: ln_fixed(rate), stage: "approved", extra: { weekend_rule: "next_working_day" })
end

Given('the borrower owes a charge of {int} on {string}') do |amount, date|
  loan = ln_loan
  on = Date.parse(date)
  loan.loan_dues.create!(entity_id: loan.entity_id, fund_id: loan.fund_id, kind: "charge", charge_type: "other_fee", charge_reason: "Late documents", user: @meera,
                         client_token: SecureRandom.uuid, period_from: on, due_on: on, original_on: on, fee_cents: amount * 100, original_total_cents: amount * 100)
end

When("I open the loan's Income tab") do
  ln_visit
  ln_open_tab("income-tab", menu: false)
  expect(page).to have_css("#loan_income, #income_empty")
end

When('I show income from {string} to {string} in {string}') do |from, to, units|
  select(from, from: "income_from")
  select(to, from: "income_to")
  select(units, from: "income_units")
  find("#income_show").click
  # The note is only there once the frame has been redrawn
  expect(page).to have_css('#loan_income th [aria-label^="Amounts are rounded to 0.01"], #loan_income th [data-bs-original-title^="Amounts are rounded to 0.01"]')
end

Then('the income table shows:') do |table|
  rows = li_rows
  table.hashes.each { |want| expect(rows.fetch(want["Month"])).to include(want.except("Month")) }
end

Then('{string} is marked as so far') do |month|
  expect(page).to have_css("#loan_income tbody tr", text: "so far", count: 1)
  expect(page).to have_css("#loan_income tbody tr", text: /#{month}\s*so far/)
end

# Read from the screen: opening + earned − received − added − reversed = closing, each month opens where the last one closed, and
# each column of movements adds up to its total
Then('every income row adds up') do
  rows = li_rows
  amount = ->(row, name) { li_amount(row[name].to_s) }
  rows.each_value do |row|
    earned = ["Interest earned", "PIK interest", "Fees and charges", "Recovery"].sum { |name| amount.call(row, name) }
    expect(amount.call(row, "Opening") + earned - amount.call(row, "Received") - amount.call(row, "Added to the loan") - amount.call(row, "Reversed")).to eq(amount.call(row, "Interest receivable")), row.inspect
  end
  months = rows.except("Total").values
  months.each_cons(2) { |a, b| expect(b["Opening"]).to eq(a["Interest receivable"][/\A[₹$][\d,.]+( \w+)?/]) }
  ["Interest earned", "PIK interest", "Fees and charges", "Recovery", "Received", "Added to the loan", "Reversed", "Tax withheld"].each do |name|
    expect(months.sum { |row| amount.call(row, name) }).to eq(amount.call(rows["Total"], name)), name
  end
  expect(page).to have_no_css("#income_mismatch")
end

Then('interest receivable moved {string}') { |amounts| expect(li_moves("income_receivable")).to eq(amounts.split("; ")) }

Then('principal moved {string}') { |amounts| expect(li_moves("income_principal")).to eq(amounts.split("; ")) }

Then('interest receivable is {string}') { |parts| expect(page).to have_css("#income_receivable_parts", text: parts) }

# The figures at the top of the loan page, behind the tabs
Then('the {string} card of the loan shows {string}') do |label, amount|
  expect(find("#loan_position .card", text: label)).to have_text(amount)
end

Then('the Income tab says {string}') do |text|
  expect(page).to have_css("#income-tab #income_empty", text:)
  expect(page).to have_no_css("#loan_income")
end

Then('the Income tab warns that SOFR for {string} is missing in {int} months') do |date, count|
  expect(page).to have_css("#income_waiting", text: "Interest from #{date} isn’t counted yet, because the SOFR rate for that date isn’t recorded.")
  expect(page).to have_css("#loan_income tbody .badge", text: "Waiting for rate", count:)
end

# The whole request, signing in included
When('I count the queries for income from {string} to {string}') do |from, to|
  start_counting_queries_by_site
  select(from, from: "income_from")
  select(to, from: "income_to")
  find("#income_show").click
  months = ((Date.parse(to).year * 12) + Date.parse(to).month) - ((Date.parse(from).year * 12) + Date.parse(from).month) + 1
  expect(page).to have_css("#loan_income tbody tr", count: months)
  stop_counting_queries_by_site
  (@li_queries ||= []) << @queries_by_site.dup
end

Then('the Income tab used the same number of queries both times, at most {int}') do |limit|
  counts = @li_queries.map { |sites| sites.values.sum }
  expect(counts.first).to be_positive
  expect(counts.uniq.size).to eq(1), @li_queries.inspect
  expect(counts.last).to be <= limit, @li_queries.last.map { |site, n| "#{n} × #{site}" }.join("\n")
end

When("I ask for the address of the loan's income") { visit loan_loan_income_path(ln_loan) }

Then('no income is shown') { expect(page).to have_no_css("#loan_income") }
