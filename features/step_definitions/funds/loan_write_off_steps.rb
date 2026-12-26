# Values, write-offs, settlements and recoveries (features/funds/debt/loan_write_off.feature). Loans come from
# loan_sample_steps.rb and receipts from loan_receipt_steps.rb; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanWriteOffSteps
  # The three places that depend on the Credit screens' own markup (loan_credit_decisions, built by the foundation package)
  def lwo_open(kind, borrower)
    visit(loan_path(ln_loan_of(borrower)))
    find("#loan_actions").click
    find("a[href*='loan_credit_decisions/new'][href*='kind=#{kind}']").click
    expect(page).to have_css("#credit_amount")
  end

  def lwo_send(reason)
    fill_in("loan_credit_decision[reason]", with: reason) if reason
    click_on("Send for approval")
  end

  # Opens the decision's popup from the loan's Credit tab
  def lwo_review(name, decision)
    ln_sign_in(name)
    visit(loan_path(decision.loan))
    find("#loan_tabs a[href='#credit-tab']").click
    find("#review_loan_credit_decision_#{decision.id}").click
    expect(page).to have_css(".modal.show #loan_credit_review")
  end

  def lw_decision(kind) = LoanCreditDecision.where(loan_id: ln_loan.id, kind:).order(:id).last

  def lw_holding(borrower) = ln_loan_of(borrower).aggregate_portfolio_investment.reload

  # The figures below the fields are redrawn a moment after typing stops
  def lw_settled = page.driver.with_playwright_page { |pw| pw.wait_for_load_state(state: "networkidle") }

  def lw_ordinary(borrower)
    PortfolioInvestment.where(fund_id: @fund.id, portfolio_company_name: borrower).order(:id)
                       .map { |row| row.attributes.slice("quantity", "net_quantity", "amount_cents", "cost_of_remaining_cents", "fmv_cents", "gain_cents", "updated_at") }
  end
end
World(LoanWriteOffSteps)

# ---------- Setup ----------

Given('{word} has its sample loan at face value') { |key| ln_sample_loan(key, valued: false) }

Given('{string} is in default from {string}') do |borrower, date|
  loan = ln_loan_of(borrower)
  # Overdue first, as the daily job would find it
  LoanPositionRefresher.call(loan)
  sent = ln_ok(ln_request { LoanCreditDecider.request(loan, kind: "default", user: @meera, attrs: { effective_on: Date.parse(date), reason: "90 days overdue" }) })
  ln_ok(ln_request { LoanCreditDecider.approve(sent.decision, user: @rahul) })
  expect(loan.reload.credit_status).to eq("default")
end

Given('Alpha Growth Fund holds {int} units of the same loan') do |units|
  loan = ln_loan
  @growth = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha Growth Fund", currency: "INR", unit_types: "A1")
  purchase = PortfolioInvestment.new(entity_id: loan.entity_id, fund: @growth, portfolio_company: loan.portfolio_company, portfolio_company_name: loan.borrower_name, investment_instrument: loan.investment_instrument,
                                     investment_date: Date.new(2026, 7, 1), quantity: units, ex_expenses_base_amount_cents: units * LoanDrawRecorder::UNIT_CENTS["INR"])
  expect(PortfolioInvestmentCreate.call(portfolio_investment: purchase)).to be_success
end

Given('I note the figures of the holding in {string}') { |borrower| @lw_ordinary = lw_ordinary(borrower) }

# ---------- Change value and Write off ----------

When('I open Change value for {}') { |borrower| lwo_open("value", borrower) }

When('I open Write off for {}') { |borrower| lwo_open("write_off", borrower) }

When(/^I type the (?:new value|principal to write off) (\d+)$/) do |amount|
  fill_in("credit_amount", with: amount)
  lw_settled
end

When('I date it {string}') do |date|
  ln_set_date("credit_effective_on", date)
  lw_settled
end

Then('the value goes from {string} to {string}, expecting {string} back') do |before, after, pct|
  within("#value_before_after") do
    expect(page).to have_css("tr", text: /Value of the loan.*#{Regexp.escape(before)}.*#{Regexp.escape(after)}/m)
    expect(page).to have_css("tr", text: /Expected recovery.*#{Regexp.escape(pct)}/m)
  end
end

Then('the value popup lists {string}') do |names|
  expect(all("#loan_holders tbody tr td:first-child", minimum: 1).map(&:text)).to eq(names.split(", "))
end

Then('the write-off popup says {string}') { |text| expect(page).to have_css("#loan_write_off_summary", text:) }

When('I send it for approval, because {string}') do |reason|
  lwo_send(reason)
  # Sent, or refused with its reasons: either way the answer is on the page before the next step
  lw_settled
end

When('I send it for approval without a reason') { lwo_send(nil) }

Then('the decision is refused with {string}') { |message| expect(page).to have_css(".modal.show", text: message) }

When('Rahul approves the {string} decision') do |kind|
  decision = lw_decision(kind)
  expect(decision).to be_requested
  lwo_review("Rahul", decision)
  within(".modal.show") { click_on("Approve") }
  expect(page).to have_no_css(".modal.show")
  expect(decision.reload).to be_approved
end

When('Rahul undoes the write-off, because {string}') do |reason|
  decision = lw_decision("write_off")
  lwo_review("Rahul", decision)
  within(".modal.show") do
    fill_in("decision_note", with: reason)
    click_on("Undo write-off")
  end
  expect(page).to have_no_css(".modal.show")
  expect(decision.reload).to be_undone
end

When('Rahul tries to undo the write-off') { lwo_review("Rahul", lw_decision("write_off")) }

Then('undoing is refused with {string}') { |message| expect(page).to have_css("#undo_refused", text: message) }

# ---------- What they did ----------

Then(/^the holding of (.+) is worth (\d+)$/) do |borrower, amount|
  expect(lw_holding(borrower).fmv_cents.to_d).to be_within(100).of(amount.to_i * 100)
end

Then("the fund's loans are worth {int}") do |amount|
  holdings = Loan.where(fund_id: @fund.id).map(&:aggregate_portfolio_investment)
  expect(holdings.sum { |holding| holding.reload.fmv_cents.to_d }).to be_within(100).of(amount * 100)
end

Then("Alpha Growth Fund's units are worth {int}") do |amount|
  expect(PortfolioInvestment.where(fund_id: @growth.id).sum(:fmv_cents).to_d).to be_within(100).of(amount * 100)
end

Then('the loan still owes {int}') do |amount|
  expect(ln_loan.outstanding_cents.to_i).to eq(amount * 100)
  expect(ln_loan.status).to eq("active")
end

Then('the loan is closed, owing nothing, with {int} payments written off') do |count|
  ln_visit
  expect(page).to have_css("#loan_dues .badge", text: "Written off", count:)
  expect(page).to have_no_css("#record_receipt")
  loan = ln_loan
  expect([loan.status, loan.outstanding_cents.to_i, loan.overdue_cents.to_i]).to eq(["closed", 0, 0])
end

Then('no payment is written off') do
  ln_visit
  expect(page).to have_css("#loan_dues")
  expect(page).to have_no_css("#loan_dues .badge", text: "Written off")
end

Then('the holding in {string} has not changed') { |borrower| expect(lw_ordinary(borrower)).to eq(@lw_ordinary) }

Then('the sale says it came from a write-off, and offers no Edit or Delete') do
  expect(page).to have_css("#loan_write_off_note a[href='#{loan_path(ln_loan)}']", text: "Open loan")
  %w[edit delete].each { |action| expect(page).to have_no_css("#portfolio_investment_#{action}_btn", visible: :all) }
end

# ---------- Settlement and recovery ----------

When('I choose that the money is {string}') do |label|
  within("#treat_as_choice") { choose(label) }
  # Ticking payments means nothing for a settlement
  expect(page).to have_no_css("#choose_payments")
end

Then('I am not asked whether the money is a settlement') { expect(page).to have_no_css("#treat_as_choice") }

When('I send a settlement of {int} by direct request') do |amount|
  browser_submit("post", loan_loan_receipts_path(ln_loan), { loan_receipt: { client_token: SecureRandom.uuid, received_on: "2027-03-31", cash: amount, treat_as: "settlement" } })
end

When('I ask to write off {int} of the loan by direct request') do |amount|
  browser_submit("post", loan_loan_credit_decisions_path(ln_loan), { kind: "write_off", loan_credit_decision: { kind: "write_off", amount:, effective_on: "2027-03-31", reason: "Borrower wound up" } })
end

When('I open Record recovery for {}') do |borrower|
  visit(loan_path(ln_loan_of(borrower)))
  find("#record_recovery").click
  expect(page).to have_css("#loan_receipt_modal.show #recovery_note")
end

When('I save the recovery') { lr_save("Recovery recorded.") }

Then('the income is labelled Recovery') do
  expect(lr_income.last.notes).to start_with("Recovery")
  expect(page).to have_css("#loan_receipts .badge", text: "Recovery")
end

# ---------- The ordinary Valuations form ----------

When('I open the Valuations form for {string}') do |borrower|
  owner = ln_borrower(borrower)
  visit(new_valuation_path('valuation[owner_id]': owner.id, 'valuation[owner_type]': "Investor"))
  # Everything the form had is still there
  %w[valuation_valuation_date valuation_per_share_value valuation_synthetic].each { |id| expect(page).to have_css("##{id}", visible: :all) }
end

Then('it points to the loan {string}') { |name| expect(page).to have_css("#loan_value_note a[href='#{loan_path(ln_loan)}']", text: name) }

Then('it says nothing about loans') { expect(page).to have_no_css("#loan_value_note") }
