# Restructuring a loan (features/funds/debt/loan_restructure.feature). Loans come from loan_sample_steps.rb and receipts from
# loan_receipt_steps.rb. A restructure that is only the starting point is made by the services; every When drives the screens.
# Worked examples: openspec/changes/debt-fund-management/phase4-restructure.md#3-worked-examples
module LoanRestructureSteps
  # What the first step asks → its answer
  LRS_CHOICES = { "New terms" => "terms", "Forgive part of the loan" => "forgive", "Add unpaid interest to the loan" => "add", "Swap for shares" => "swap" }.freeze
  # Table label => field on the popup
  LRS_FIELDS = { "Principal" => "credit_amount", "Shares" => "restructure_share_count", "Share price" => "restructure_share_price", "Share name" => "restructure_share_name",
                 "Worth" => "restructure_value" }.freeze
  # Table label => what the form sends
  LRS_SENT = { "Worth" => :value, "Shares" => :share_count, "Share price" => :share_price, "Share name" => :share_name, "Share currency" => :share_currency }.freeze

  def lrs_decision = lw_decision("restructure")

  def lrs_open(borrower)
    visit(loan_path(ln_loan_of(borrower)))
    find("#loan_actions").click
    find("#credit_restructure").click
    expect(page).to have_css("#loan_credit_decision_modal.show #restructure_choices")
  end

  def lrs_choose(label)
    key = LRS_CHOICES.fetch(label)
    find("#restructure_#{key}").click
    find("#restructure_continue").click
    expect(page).to have_css(key == "terms" ? "#restructure_terms_note" : "#restructure_intro")
  end

  # Ticks exactly these payments: dates as shown, "all" or "none"
  def lrs_tick(wanted)
    all("#restructure_dues .form-check label", minimum: 1).pluck(:for).each do |id|
      # Looked up again each time: the list is drawn again a moment after every change
      date = find("#restructure_dues label[for='#{id}']").text[%r{\A[\d/]+}]
      on = wanted == "all" || date.in?(wanted.split(", "))
      on ? check(id) : uncheck(id)
    end
  end

  def lrs_fill(table)
    rows = table.rows_hash
    # The date decides which payments are listed, so it goes first
    ln_set_date("credit_effective_on", rows["From"]) if rows["From"]
    lrs_tick(rows["Payments"]) if rows["Payments"]
    select(rows["Share currency"], from: "restructure_share_currency") if rows["Share currency"]
    LRS_FIELDS.each { |label, id| fill_in(id, with: rows[label]) if rows[label] }
  end

  # The same answers, read as the popup's controller reads them
  def lrs_attrs(date, rows)
    loan = ln_loan
    dues = loan.loan_dues.live.order(:due_on)
    ids = case rows["Payments"]
          when nil then nil
          when "none" then [""]
          when "all" then dues.where(due_on: ..Date.parse(date)).pluck(:id)
          else dues.where(due_on: rows["Payments"].split(", ").map { |text| Date.strptime(text, "%d/%m/%Y") }).pluck(:id)
          end
    sent = LRS_SENT.filter_map { |label, field| [field, rows[label]] if rows[label] }.to_h
    sent[:share_name] ||= "#{loan.borrower_name} Equity Shares (from loan)" if rows["Choice"] == "Swap for shares"
    sent[:due_ids] = ids if ids
    amount = { amount_cents: rows["Principal"].to_d * 100 } if rows["Principal"]
    LoanRestructureInputs.call(loan, sent, choice: LRS_CHOICES.fetch(rows["Choice"])).merge(effective_on: Date.parse(date), reason: "Agreed with the borrower", **amount.to_h)
  end

  def lrs_ask(date, table)
    LoanPositionRefresher.call(ln_loan)
    ln_ok(ln_request { LoanCreditDecider.request(ln_loan, kind: "restructure", user: @meera, attrs: lrs_attrs(date, table.rows_hash)) }).decision
  end

  def lrs_instrument(name) = InvestmentInstrument.find_by!(entity_id: @fund.entity_id, name:)

  def lrs_buys(name) = PortfolioInvestment.where(fund_id: @fund.id, investment_instrument_id: lrs_instrument(name).id).where("quantity > 0")

  # Everything a restructure can change, read afresh
  def lrs_figures
    loan = ln_loan
    holding = loan.aggregate_portfolio_investment
    { credit: loan.credit_status, status: loan.status, owed: loan.outstanding_cents.to_i, overdue: loan.overdue_cents.to_i,
      dues: loan.loan_dues.live.order(:due_on, :id).map { |due| [due.due_on, due.interest_cents.to_i, due.principal_cents.to_i, due.settled_cents.to_i, due.state] },
      lots: holding.portfolio_investments.order(:id).map { |row| [row.quantity.to_d, row.net_quantity.to_d, row.cost_of_remaining_cents.to_i, row.fmv_cents.to_i, row.transfer_quantity.to_d, row.notes] },
      gain: holding.gain_cents.to_i, price: LoanHoldingPrice.new(loan).current&.per_share_value_cents&.to_d }
  end

  # Bought or sold outside the loan, as the investment form does
  def lrs_trade(name, quantity, amount)
    line = lrs_instrument(name)
    row = PortfolioInvestment.new(entity_id: @fund.entity_id, fund: @fund, portfolio_company: line.portfolio_company, portfolio_company_name: line.portfolio_company.investor_name, investment_instrument: line,
                                  investment_date: Time.zone.today, quantity:, ex_expenses_base_amount_cents: amount * 100)
    result = PortfolioInvestmentCreate.call(portfolio_investment: row)
    expect(result).to be_success, row.errors.full_messages.to_sentence
  end

  def lrs_swap = StockConversion.find_by!(to_instrument_id: lrs_decision.share_instrument_id)

  def lrs_ordinary = PortfolioInvestment.where(fund_id: @fund.id, portfolio_company_name: "Zephyr Mills").order(:id)
end
World(LoanRestructureSteps)

# ---------- Setup ----------

Given('the loan was restructured from {string}:') do |date, table|
  ln_ok(ln_request { LoanCreditDecider.approve(lrs_ask(date, table), user: @rahul) })
end

Given('this restructure waits for approval, from {string}:') { |date, table| expect(lrs_ask(date, table)).to be_requested }

Given('the fund sells {word} first') do |order|
  # "oldest" lots, or a share of "every" lot at the average cost
  @fund.update!(portfolio_cost_type: order == "oldest" ? "FIFO" : "WTD_AVG")
end

# $0.6m at 82.00 and $0.4m at 84.00 (E-D)
Given('Harbor Freight owes a dollar loan lent in two draws') do
  { "2026-11-14" => 82, "2026-12-14" => 84, "2027-03-31" => 86 }.each { |date, rate| ExchangeRate.create!(entity_id: @fund.entity_id, from: "USD", to: "INR", rate:, as_of: Date.parse(date)) }
  loan = ln_make_loan("Harbor Freight", "12% dollar note", amount: 1_000_000, from: "2026-11-14", to: "2029-11-14", interest: ln_fixed(12), stage: "approved", currency: "USD")
  ln_lend(loan, 600_000, "2026-11-14")
  ln_lend(loan, 400_000, "2026-12-14")
end

Given('no dollar rate is recorded any more') { ExchangeRate.where(entity_id: @fund.entity_id, from: "USD").update_all(from: "EUR") }

Given('Kaveri pays interest on the full loan amount') do
  loan = ln_make_loan("Kaveri Logistics", "16% term loan", amount: 60_000_000, from: "2026-11-14", to: "2029-11-14", interest: ln_fixed(16).merge(charged_on: "face"), stage: "approved")
  ln_lend(loan, 60_000_000, "2026-11-14")
end

Given('the fund already holds Kaveri Equity Shares, valued at 700 each') do
  ln_hold(@fund, "Kaveri Logistics", "Kaveri Equity Shares", 1_000_000)
  line = lrs_instrument("Kaveri Equity Shares")
  Valuation.create!(owner: line.portfolio_company, entity_id: @fund.entity_id, investment_instrument_id: line.id, valuation_date: Date.new(2027, 3, 1), per_share_value_cents: 70_000, source: "manual")
end

Given('new terms for the loan are waiting for approval') do
  latest = ln_loan.latest_version
  version = LoanTermsVersion.new(latest.slice(:entity_id, :investment_instrument_id, :terms, :schedule_source).merge(version_no: latest.version_no + 1))
  ln_ok(ln_request { LoanTermsAction.save(version, { terms: latest.terms.merge("interest" => latest.terms["interest"].merge("rate_pct" => "12")), effective_from: "2027-05-14" }, user: @meera) })
  ln_ok(ln_request { LoanTermsAction.submit(version, user: @meera) })
end

Given('{int} of the swapped shares were sold') { |count| lrs_trade("Kaveri Logistics Equity Shares (from loan)", -count, count * 900) }

Given('{int} more were bought on the line of the swapped shares') { |count| lrs_trade("Kaveri Logistics Equity Shares (from loan)", count, count * 900) }

Given('I note every figure of the loan') do
  LoanPositionRefresher.call(ln_loan)
  @lrs_figures = lrs_figures
end

# ---------- The popup ----------

When('I open Restructure for {}') { |borrower| lrs_open(borrower) }

When('I choose the restructure {string}') { |label| lrs_choose(label) }

When('I fill the restructure with:') { |table| lrs_fill(table) }

When('I value the rest at the {string}') do |label|
  # Offered once the figures typed so far have been worked out
  find("#restructure_offers button", text: label).click
  expect(find("#restructure_value").value).to be_present
end

When('I send the restructure, because {string}') do |reason|
  fill_in("loan_credit_decision_reason", with: reason)
  find("#send_decision").click
  expect(page).to have_no_css("#loan_credit_decision_modal.show")
  expect(lrs_decision).to be_requested
end

Then('the restructure popup says {string}') { |text| expect(page).to have_css("#loan_credit_decision_modal.show", text:) }

Then("the restructure popup doesn't say {string}") do |text|
  expect(page).to have_css("#loan_restructure_summary")
  expect(page).to have_no_css("#loan_credit_decision_modal.show", text:)
end

Then('it explains the four choices, each with an example') do
  within("#restructure_choices") do
    LoanRestructureSteps::LRS_CHOICES.each_value { |key| expect(page).to have_css("label[for='restructure_#{key}']", text: "Example:") }
  end
end

Then('it names the action to use instead:') do |table|
  table.rows_hash.each { |what, action| expect(page).to have_css("#restructure_other_actions tr", text: /#{Regexp.escape(what)}.*#{Regexp.escape(action)}/m) }
end

Then('the restructure changes:') do |table|
  table.raw.each do |label, before, after|
    expect(page).to have_css("#restructure_before_after tbody tr", text: /\A\s*#{Regexp.escape(label)}.*#{Regexp.escape(before)}.*#{Regexp.escape(after)}/m)
  end
end

Then('Restructure is greyed out, because {string}') do |reason|
  ln_visit
  find("#loan_actions").click
  # The reason is in the tooltip, not printed inside the menu
  find("#credit_restructure_unavailable", exact_text: "Restructure").hover
  expect(page).to have_css(".tooltip", text: reason)
end

Then('I can only read why the restructure is not possible: {string}') { |text| expect(page).to have_css("#restructure_blocked", text:) }

Then('Change terms opens, saying {string}') { |text| expect(page).to have_css("#loan_credit_decision_modal.show #restructure_terms_note", text:) }

When('I start the new terms from there') do
  find("#restructure_change_terms_confirm").click
  expect(page).to have_css("#loan_terms_form")
end

When('I send the new terms the loan has as a draft') do
  latest = ln_loan.latest_version
  version = LoanTermsVersion.new(latest.slice(:entity_id, :investment_instrument_id, :terms, :schedule_source).merge(version_no: latest.version_no + 1))
  ln_ok(ln_request { LoanTermsAction.save(version, { terms: latest.terms, effective_from: "2027-05-14" }, user: @meera) })
  visit finish_loan_terms_version_path(version)
  find("#submit_terms").click
end

Then('the new terms are not sent, because {string}') do |reason|
  expect(page).to have_content(reason)
  expect(ln_loan.latest_version).to be_editable
end

# ---------- Deciding ----------

When('{word} opens the restructure') { |name| lwo_review(name, lrs_decision) }

When('{word} approves the restructure') do |name|
  decision = lrs_decision
  lwo_review(name, decision)
  within("#loan_credit_decision_modal.show") { find("#approve_decision").click }
  expect(page).to have_no_css("#loan_credit_decision_modal.show")
  expect(decision.reload).to be_approved
end

When('{word} undoes the restructure, because {string}') do |name, reason|
  decision = lrs_decision
  lwo_review(name, decision)
  within("#loan_credit_decision_modal.show") do
    fill_in("decision_note", with: reason)
    find("#undo_decision").click
  end
  expect(page).to have_no_css("#loan_credit_decision_modal.show")
  expect(decision.reload).to be_undone
end

When('I withdraw the restructure from the loan page') do
  decision = lrs_decision
  ln_visit
  find("#withdraw_restructure").click
  expect(page).to have_no_css("#withdraw_restructure")
  expect(decision.reload).to be_withdrawn
end

When('I choose Change and send again') do
  lcb_open_tab
  find("#send_again_#{lrs_decision.id}").click
  expect(page).to have_css("#loan_credit_decision_modal.show #restructure_intro")
end

When('I choose Update and send again') do
  find("#restructure_send_again").click
  expect(page).to have_css("#loan_credit_decision_modal.show #restructure_intro")
end

Then('the figures are out of date: {string}') { |text| expect(page).to have_css("#restructure_stale", text:) }

Then('Approve is greyed out') { expect(page).to have_css("#approve_decision:disabled") }

Then('the restructure popup is filled with principal {int}') { |amount| expect(find("#credit_amount").value.to_d).to eq(amount) }

Then('Past decisions shows the restructure as {string}, {string}') do |status, text|
  lcb_open_tab
  row = find("#loan_credit_decision_#{lrs_decision.id}")
  expect(row).to have_css(".badge", text: status)
  expect(row).to have_content(text)
end

# ---------- What it did ----------

Then('every figure of the loan is as I noted') { expect(lrs_figures).to eq(@lrs_figures) }

Then('the loan owes {int}, with {int} overdue') do |owed, overdue|
  loan = ln_loan
  expect([loan.outstanding_cents.to_i, loan.overdue_cents.to_i]).to eq([owed * 100, overdue * 100])
end

# The purchases still held on one line, in the fund's currency
Then('the fund holds {int} of {string}, which cost {int} and are worth {int}') do |units, name, cost, worth|
  buys = lrs_buys(name)
  expect(buys.sum(:net_quantity).to_d).to be_within(0.01).of(units)
  expect(buys.sum(:cost_of_remaining_cents).to_d).to be_within(100).of(cost * 100)
  expect(buys.sum(:fmv_cents).to_d).to be_within(100).of(worth * 100)
end

Then('the final loss on the loan is {int}') { |amount| expect(-lw_holding(ln_loan.borrower_name).gain_cents.to_d).to be_within(100).of(amount * 100) }

Then('the fund still has {int} purchase(s) of {string}') { |count, name| expect(lrs_buys(name).count).to eq(count) }

Then('there is one line named {string}, priced only at {int}') do |name, price|
  lines = InvestmentInstrument.where(entity_id: @fund.entity_id, name:)
  expect(lines.count).to eq(1)
  expect(Valuation.where(investment_instrument_id: lines.first.id, source: "manual").map { |v| v.per_share_value_cents.to_i }).to eq([price * 100])
end

Then('the loan closed as {string}') do |label|
  ln_visit
  expect(page).to have_css("#loan_next_step", text: "Closed: #{label}")
  expect(ln_loan.status).to eq("closed")
end

# ---------- The holding's own screens (X-J) ----------

When('I open the purchase of the swapped shares') { visit portfolio_investment_path(lrs_swap.to_portfolio_investment) }

Then('it says a restructure made it, links to the loan, and offers no Edit or Delete') do
  expect(page).to have_css("#loan_restructure_note a[href='#{loan_path(ln_loan)}']", text: "Open loan")
  %w[edit delete].each { |action| expect(page).to have_no_css("#portfolio_investment_#{action}_btn", visible: :all) }
end

When("I reverse the swap's conversion by direct request") do
  browser_submit("post", reverse_stock_conversion_path(lrs_swap))
  expect(page).to have_content("Access Denied")
end

When('I delete the holding of the swapped shares by direct request') do
  browser_submit("delete", aggregate_portfolio_investment_path(lrs_swap.to_portfolio_investment.aggregate_portfolio_investment))
  expect(page).to have_content("Access Denied")
end

# ---------- An ordinary conversion in the same fund ----------

When('I convert {int} of the preference shares into {int} {string}') do |from, to, name|
  @lrs_ordinary = lrs_ordinary.map { |row| [row.id, row.net_quantity.to_d, row.cost_of_remaining_cents.to_i, row.fmv_cents.to_i] }
  purchase = lrs_ordinary.first
  InvestmentInstrument.create!(entity_id: @fund.entity_id, portfolio_company: purchase.portfolio_company, name:, currency: "INR", category: "Unlisted", sub_category: "Equity")
  visit new_stock_conversion_path(stock_conversion: { from_portfolio_investment_id: purchase.id })
  select(name, from: "stock_conversion_to_instrument_id")
  fill_in("stock_conversion_from_quantity", with: from)
  fill_in("stock_conversion_to_quantity", with: to)
  ln_set_date("stock_conversion_conversion_date", "31/03/2027")
  click_on("Save")
  expect(page).to have_content("Stock conversion was successfully created.")
end

When('I reverse that conversion') do
  click_on("Reverse")
  within("#confirmModal") { click_on("Proceed") }
  expect(page).to have_content("Stock conversion was successfully reversed.")
end

Then('the preference shares are as they were') do
  expect(lrs_ordinary.map { |row| [row.id, row.net_quantity.to_d, row.cost_of_remaining_cents.to_i, row.fmv_cents.to_i] }).to eq(@lrs_ordinary)
end
