# Period close (features/funds/debt/loan_period_close.feature, and X39 in features/security/debt_fund_isolation.feature).
# Setup goes through the services; what the scenario is about is done on the screens. Amounts in steps are in lakh.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
module LoanPeriodCloseSteps
  PC_QUARTER = Date.new(2027, 1, 1)..Date.new(2027, 3, 31)
  # Statement account => the system account it is, for a fund with a ledger
  PC_ACCOUNTS = { "Bank" => %w[asset bank], "Drawdown receivable" => %w[asset drawdown_receivable], "Investments at cost" => %w[asset investments_cost],
                  "Fair value adjustment" => %w[asset fv_adjustment], "Contributions" => %w[capital contributions], "Distributions" => %w[capital distributions],
                  "Realised gain" => %w[gain_loss realised_gain], "Change in unrealised gain" => %w[gain_loss unrealised_gain],
                  "Tax payable" => %w[liability tds_payable], "Fee payable" => %w[liability fee_payable] }.freeze

  def pc_quarter = PC_QUARTER

  def pc_close = LoanPeriodClose.live.find_by!(fund_id: @fund.id, period_to: PC_QUARTER.last)

  def pc_lakh(cents) = (cents.to_d / 10_000_000).round(2)

  # "₹58,88,279.00" on a screen, in lakh; a dash is nothing
  def pc_shown(text) = (text[/-?₹-?[\d,.]+/].to_s.delete("₹,").to_d / 100_000).round(2)

  def pc_value(loan, pct, date)
    Valuation.create!(owner: loan.portfolio_company, entity_id: loan.entity_id, investment_instrument_id: loan.investment_instrument_id, valuation_date: date,
                      per_share_value_cents: LoanDrawRecorder::UNIT_CENTS["INR"] * pct.to_d / 100, source: "manual")
  end

  def pc_ok(result)
    expect(result.errors).to eq([])
    result.close
  end

  def pc_submit(by:) = pc_ok(ln_request { LoanCloseApprover.submit(@fund, PC_QUARTER, user: by) })

  def pc_open = visit(fund_loan_period_closes_path(@fund, period_to: PC_QUARTER.last.iso8601))

  # Opens a popup and clicks its button
  def pc_popup(link, &)
    find(link).click
    expect(page).to have_css("#loan_period_close_modal.show .modal-footer")
    within("#loan_period_close_modal", &)
  end

  def pc_ledger(fund)
    fund.entity.permissions.set(:enable_fund_ledger)
    fund.entity.save!
    FinancialStatementSetup.ensure!(fund)
    fund.financial_statement_setting.update!(fiscal_year_start_month: 4)
    setup = FinancialStatementSetup.new(fund)
    PC_ACCOUNTS.each do |name, (type, kind)|
      account = FinancialStatementAccount.find_by(fund_id: fund.id, name:) || FinancialStatementAccount.create!(fund:, entity_id: fund.entity_id, name:, account_type: type).tap { |made| setup.place_account(made) }
      FundLedgerSystemAccount.create!(fund:, entity_id: fund.entity_id, kind:, account:)
    end
    FundLedgerSetting.create!(fund:, entity_id: fund.entity_id, go_live_date: Date.new(2026, 4, 1), enabled: true)
    fund.reload
  end

  # { account name => lakh } on a date, from the ledger's own recipes and approved journals
  def pc_balances(fund, date)
    balances = FundLedgerLegDeriver.balances(FundLedgerContext.new(fund, fund.fund_ledger_setting), cut_offs: { "end" => date })
    names = FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :name).to_h
    balances.to_h { |id, sums| [names[id], pc_lakh(sums["end"])] }
  end

  def pc_journal_lines(journal)
    names = FinancialStatementAccount.where(fund_id: @fund.id).pluck(:id, :name).to_h
    journal.lines.to_h { |line| [names[line.financial_statement_account_id], pc_lakh(line.amount_cents)] }
  end

  def pc_facts(fund)
    calcs = FundPortfolioCalcs.new(fund.reload, PC_QUARTER.last)
    { fmv: calcs.fmv_cents, nca: calcs.net_current_assets_cents, rvpi: calcs.rvpi, tvpi: calcs.tvpi, xirr: calcs.xirr, ledger: pc_balances(fund, PC_QUARTER.last),
      journals: FundLedgerJournal.where(fund_id: fund.id).order(:id).map { |journal| journal.attributes.except("updated_at") } }
  end

  def pc_entry(fund, rupees, date)
    AccountEntry.create!(entity_id: fund.entity_id, fund:, name: "Net Current Assets", entry_type: "Balance", amount_cents: rupees * 100, reporting_date: date, period: "As of Date")
  end
end
World(LoanPeriodCloseSteps)

# ---------- Setup ----------

# Nila paid on 01/01/2027, Kaveri unpaid since 14/02/2027, Orion in default from 11/12/2026
Given(/^the three loans of the quarter(, with no value for Orion)?$/) do |no_value|
  nila = ln_sample_loan("Nila", valued: false)
  ln_pay_dues(nila, 3)
  kaveri = ln_sample_loan("Kaveri", valued: false)
  orion = ln_sample_loan("Orion", valued: false)
  pc_value(nila, 100, pc_quarter.last)
  pc_value(kaveri, 95, pc_quarter.last)
  pc_value(orion, 40, pc_quarter.last) unless no_value
  step %("Orion Textiles" is in default from "2026-12-11")
end

Given('the fund keeps a ledger from {string}') do |date|
  pc_ledger(@fund)
  expect(@fund.fund_ledger_setting.go_live_date).to eq(Date.parse(date))
end

Given('{string} has a loan of {int} bought at {int}% from {string} to {string} at {int}') do |borrower, amount, pct, from, to, rate|
  loan = ln_make_loan(borrower, "Discount loan", amount:, from:, to:, interest: ln_fixed(rate), stage: "approved", extra: { principal: { face_value: amount.to_s, issue_price_pct: pct.to_s } })
  ln_lend(loan, amount, from)
end

Given('the loan is valued at {float}% on {string}') { |pct, date| pc_value(ln_loan, pct, Date.parse(date)) }

Given('Nila has its sample loan with three payments received less tax') do
  ln_sample_loan("Nila", valued: false)
  %w[2026-07-01 2026-10-01 2027-01-01].each { |date| li_receive(3_150_000, date, tax: 350_000) }
end

Given('Orion owes a charge of {int} on {string}') do |amount, date|
  ln_ok(ln_request { LoanChargeRecorder.call(ln_loan_of("Orion Textiles"), { charge_type: "other_fee", amount_cents: amount * 100, due_on: Date.parse(date), charge_reason: "Late documents", client_token: SecureRandom.uuid }, user: @meera) })
end

Then('Orion still owes the charge') do
  charge = ln_loan_of("Orion Textiles").loan_dues.live.find_by!(kind: "charge")
  expect(charge.unpaid_cents.to_i).to eq(10_000_000)
end

# An earlier close, only as something to follow: its receivable is what Jan–Mar starts from
Given('Oct–Dec 2026 was closed') do
  LoanPeriodClose.create!(fund: @fund, entity_id: @fund.entity_id, period_from: Date.new(2026, 10, 1), period_to: Date.new(2026, 12, 31), status: "closed",
                          submitted_by: @meera, submitted_at: Time.current, closed_by: @rahul, closed_at: Time.current)
end

Given('Anita has sent the close for approval') do
  @anita ||= ln_make_user("Anita", "Das", @fund.entity, roles: %i[company_admin])
  pc_submit(by: @anita)
end

Given('Jan–Mar 2027 is closed') do
  pc_submit(by: @meera)
  pc_ok(ln_request { LoanCloseApprover.approve(pc_close, user: @rahul) })
end

Given('the fund has a typed Net Current Assets entry of {int} on {string}') { |rupees, date| pc_entry(@fund, rupees, Date.parse(date)) }

Given('both funds have a ledger and a typed Net Current Assets entry of {int}') do |rupees|
  [@fund, @growth].each do |fund|
    pc_ledger(fund)
    pc_entry(fund, rupees, pc_quarter.last)
  end
end

Given('the fund has {int} more loans') do |count|
  count.times do |i|
    loan = ln_make_loan("Borrower #{i + 1}", "Term loan", amount: 10_000_000, from: "2026-06-12", to: "2029-06-12", interest: ln_fixed(12), stage: "approved")
    ln_lend(loan, 10_000_000, "2026-06-12")
  end
end

# ---------- The page ----------

When('I open Period close') do
  # The page's own queries, for the budget
  counter = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
    @pc_queries = payload[:queries_count].to_i - payload[:cached_queries_count].to_i if payload[:controller] == "LoanPeriodClosesController"
  end
  pc_open
  expect(page).to have_css("#loan_close_figures")
ensure
  ActiveSupport::Notifications.unsubscribe(counter)
end

Then('the page took at most {int} queries') { |budget| expect(@pc_first_queries = @pc_queries).to be_between(1, budget) }

Then('the page took no more queries than before') { expect(@pc_queries).to be_between(1, @pc_first_queries) }

Then('the close shows, in lakh:') do |table|
  heads = all("#loan_close_figures thead th").map { |th| th.text.strip }
  rows = all("#loan_close_figures tbody tr, #loan_close_figures tfoot tr").to_h do |tr|
    cells = tr.all("td").map { |td| td.text.strip }
    [cells.first.lines.first.strip, heads.zip(cells).to_h]
  end
  expect(rows.keys).to eq(table.hashes.pluck("Loan"))
  table.hashes.each do |wanted|
    wanted.except("Loan").each { |head, lakh| expect(pc_shown(rows.fetch(wanted["Loan"]).fetch(head))).to eq(lakh.to_d), "#{wanted['Loan']}, #{head}: #{rows[wanted['Loan']][head]}" }
  end
end

Then('the checklist says {string}') { |text| expect(page).to have_css("#loan_close_checklist", text:) }

Then('the checklist says {float} of {float} lakh was received') do |received, due|
  amounts = find("#close_step_payments").text.scan(/₹[\d,.]+\d/).map { |amount| pc_shown(amount) }
  expect(amounts.first(2)).to eq([received.to_d, due.to_d])
end

Then('I see the close of {string}') { |label| expect(page).to have_css("h1", text: "Period close: #{label}") }

Then('the close is {string}') { |status| expect(page).to have_css("#loan_close_status", text: status) }

Then('a warning asks to take loan interest out of the entry of {string}') do |amount|
  expect(page).to have_css("#close_warnings li", text: /Net Current Assets entry of #{Regexp.escape(amount)}.*take it out/)
end

# ---------- Steps of a close ----------

When('I submit the close for approval') do
  pc_popup("#submit_close") { find("#confirm_submit_close").click }
  expect(page).to have_content("Jan–Mar 2027 was sent for approval.")
end

When('I approve the close') do
  pc_open
  pc_popup("#approve_close") { find("#confirm_close_step").click }
  expect(page).to have_content("Jan–Mar 2027 is closed.")
end

When('I try to approve the close') do
  pc_open
  pc_popup("#approve_close") { find("#confirm_close_step").click }
end

Then('the close is refused: {string}') do |message|
  expect(page).to have_css("#close_errors li", text: message)
  expect(pc_close.status).to eq("submitted")
end

Then('Rahul is asked to approve it by email and in the app') do
  note = Noticed::Notification.where(recipient: @rahul).includes(:event).find { |one| one.event.is_a?(LoanCloseNotifier) }
  expect(note.message).to eq("Closing Alpha Credit Fund I: Jan–Mar 2027 is waiting for approval")
  expect(ActionMailer::Base.deliveries.map(&:subject).join("\n")).to include("A loan period is waiting for approval: Alpha Credit Fund I")
end

Then('interest receivable of {float} lakh is saved, and no journal') do |lakh|
  close = pc_close
  expect(pc_lakh(close.loan_period_figures.sum(:receivable_fund_cents))).to eq(lakh.to_d)
  expect(close.closed_by).to eq(@rahul)
  expect(close.fund_ledger_journal_id).to be_nil
  expect(page).to have_css("#close_journal", text: "No journal was posted")
end

Then('Approve is greyed out: {string}') do |reason|
  expect(find("#approve_close_disabled")["data-bs-title"] || find("#approve_close_disabled")["data-bs-original-title"]).to eq(reason)
  # A missing value is named under step 2, beside the button that enters it
  expect(page).to have_css("#close_missing_values", text: reason)
  expect(page).to have_css("#close_step_values #enter_values", text: "Enter values")
  expect(page).to have_no_css("#submit_close")
end

When('I enter {int} as the value of Orion') do |rupees|
  pc_popup("#enter_values") do
    fill_in("value_#{ln_loan_of('Orion Textiles').id}", with: rupees)
    find("#save_close_values").click
  end
  expect(page).to have_content("Values saved.")
end

Then("Orion's price on {string} is {int}% of its face value") do |date, pct|
  price = Valuation.find_by!(investment_instrument_id: ln_loan_of("Orion Textiles").investment_instrument_id, valuation_date: Date.parse(date), source: "manual")
  expect(price.per_share_value_cents.to_d).to eq(LoanDrawRecorder::UNIT_CENTS["INR"].to_d * pct / 100)
end

# ---------- Reopening ----------

Then('Oct–Dec 2026 can\'t be reopened: {string}') do |reason|
  visit(fund_loan_period_closes_path(@fund, period_to: "2026-12-31"))
  tip = find("#reopen_close_disabled")
  expect(tip["data-bs-title"] || tip["data-bs-original-title"]).to eq(reason)
end

When('I ask to reopen Jan–Mar 2027: {string}') do |reason|
  pc_open
  pc_popup("#reopen_close") do
    fill_in("close_note", with: reason)
    find("#confirm_close_step").click
  end
  expect(page).to have_content("Reopening Jan–Mar 2027 was sent for approval.")
end

When('I approve reopening it') do
  pc_open
  pc_popup("#approve_reopen") { find("#confirm_close_step").click }
  expect(page).to have_content("Jan–Mar 2027 is open again.")
end

Then('the journal is reversed, the period is open and its figures stay in Past closes') do
  close = LoanPeriodClose.where(fund_id: @fund.id, status: "reopened").last
  posted = pc_journal_lines(close.fund_ledger_journal)
  expect(close.reversal_journal.status).to eq("approved")
  expect(pc_journal_lines(close.reversal_journal)).to eq(posted.transform_values(&:-@))
  expect(close.loan_period_figures.count).to eq(3)
  expect(page).to have_css("#past_closes tbody tr", text: /Jan–Mar 2027.*Reopened.*Late receipt/m)
  expect(LoanReceiptPoster.period_closed?(ln_loan, pc_quarter.last)).to be(false)
end

When('I ask to use {string} for a receipt') do |date|
  visit(loan_path(ln_loan_of("Kaveri Logistics")))
  find("#record_receipt").click
  find("#loan_receipt_modal.show #loan_receipt_form")
  ln_set_date("loan_receipt_received_on", I18n.l(Date.parse(date)))
  fill_in("loan_receipt_cash", with: 2_400_000)
end

Then('the date is free') do
  expect(page).to have_css("#receipt_preview")
  expect(page).to have_no_css("#receipt_errors")
end

# ---------- The Overview ----------

Then('the period close needs attention: {string}') { |title| expect(find("#attention_period_close")).to have_content(title) }

Then('no period close needs attention') do
  expect(page).to have_css("#loan_attention")
  expect(page).to have_no_css("#attention_period_close")
end

When('I choose Prepare close') { find("#attention_period_close a", text: "Prepare close").click }

# ---------- Closed dates ----------

When('I open the loan of {string} and try to record a receipt of {int} on {string}') do |borrower, amount, date|
  lr_open(borrower)
  ln_set_date("loan_receipt_received_on", date)
  fill_in("loan_receipt_cash", with: amount)
  find("#save_receipt").click
end

# From the loan's page, as the browser sends the reverse form
When("I ask to reverse Nila's receipt of {string}") do |date|
  @pc_receipt = LoanReceipt.live.find_by!(loan: ln_loan_of("Nila Foods"), received_on: Date.parse(date))
  browser_submit("post", reverse_loan_receipt_path(@pc_receipt), { reversal_reason: "Wrong loan" })
end

Then('reversing it is refused with {string}') do |message|
  expect(page).to have_content(message)
  expect(@pc_receipt.reload).to be_live
end

Then('a charge, a draw, a default and a new value dated {string} are refused') do |date|
  on = Date.parse(date)
  loan = ln_loan_of("Kaveri Logistics")
  ask = ->(kind, attrs) { LoanCreditDecider.request(loan, kind:, user: @meera, attrs: { effective_on: on, reason: "Late", **attrs }) }
  answers = [LoanChargeRecorder.call(loan, { charge_type: "other_fee", amount_cents: 100, due_on: on, charge_reason: "Fee", client_token: SecureRandom.uuid }, user: @meera),
             LoanDrawRecorder.call(loan, drawn_on: on, amount_cents: 100, client_token: SecureRandom.uuid, user: @meera), ask.call("default", {}), ask.call("value", { amount_cents: 100 })]
  answers.each { |answer| expect(answer.errors.join).to include("falls in a closed period") }
end

# ---------- Journals ----------

Then("the close's journal is approved by Rahul:") do |table|
  journal = pc_close.fund_ledger_journal
  expect(journal.status).to eq("approved")
  expect(journal.approved_by).to eq(@rahul)
  expect(journal).to be_balanced
  expect(pc_journal_lines(journal)).to eq(table.rows_hash.transform_values(&:to_d))
end

Then("its journal can't be reversed from the ledger") do
  journal = pc_close.fund_ledger_journal
  visit(fund_ledger_journal_path(journal))
  expect(page).to have_content("Loan interest, Jan–Mar 2027")
  browser_submit("post", reverse_fund_ledger_journal_path(journal), { journal_date: "2027-03-31" })
  expect(page).to have_content("Access Denied")
  expect(FundLedgerJournal.where(reversal_of_id: journal.id).count).to eq(0)
end

When('I record {int} cash and {int} TDS from {string}') do |cash, tax, borrower|
  lr_open(borrower)
  fill_in("loan_receipt_cash", with: cash)
  fill_in("loan_receipt_tax", with: tax)
  lr_settled
  lr_save
end

Then('a draft journal is prepared for the receipt:') do |table|
  journal = LoanReceipt.live.order(:id).last.fund_ledger_journal
  expect(journal.status).to eq("draft")
  expect(journal).to be_balanced
  expect(pc_journal_lines(journal)).to eq(table.rows_hash.transform_values(&:to_d))
end

Then("the receipt's journal moves {float} lakh from realised to unrealised gain") do |lakh|
  receipt = LoanReceipt.live.order(:id).last
  expect(pc_lakh(receipt.uplift_cents)).to eq(lakh.to_d)
  expect(pc_journal_lines(receipt.fund_ledger_journal)).to include("Realised gain" => -lakh.to_d, "Change in unrealised gain" => lakh.to_d)
end

Given('every draft journal is approved') do
  FundLedgerJournal.where(fund_id: @fund.id, status: "draft").find_each do |journal|
    expect(ln_request { FundLedgerJournalAction.submit(journal, user: @meera, notify: false) }).to be_ok
    result = ln_request { FundLedgerJournalAction.approve(journal, user: @rahul) }
    expect(result).to be_ok, result.error
  end
end

Then('on {string} the ledger has, in lakh:') do |date, table|
  balances = pc_balances(@fund, Date.parse(date))
  table.rows_hash.each { |name, lakh| expect(balances.fetch(name, 0)).to eq(lakh.to_d), "#{name}: #{balances[name]}" }
end

# ---------- Safety ----------

When(/^the close's journal is (changed by 1 rupee|put back)$/) do |what|
  by = what == "put back" ? -100 : 100
  # Balanced all the same, and past every check of the ledger
  pc_close.fund_ledger_journal.lines.each { |line| line.update_columns(amount_cents: line.amount_cents + by) }
end

Then('approving is refused with {string}') do |message|
  result = ln_request { LoanCloseApprover.approve(pc_close, user: @rahul) }
  expect(result.error).to include(message)
  expect(pc_close.status).to eq("submitted")
end

When('a receipt arrives before the approval') do
  result = ln_request { LoanReceiptPoster.call(ln_loan_of("Kaveri Logistics"), { received_on: Date.new(2027, 3, 20), cash_cents: 240_000_000, tax_cents: 0, client_token: SecureRandom.uuid }, user: @meera) }
  @pc_receipt = ln_ok(result).receipt
end

When('that receipt is reversed') { ln_ok(ln_request { LoanReceiptPoster.reverse(@pc_receipt, user: @meera, reason: "Wrong loan") }) }

When('the close is approved twice') do
  pc_ok(ln_request { LoanCloseApprover.approve(pc_close, user: @rahul) })
  expect(ln_request { LoanCloseApprover.approve(pc_close, user: @rahul) }.error).to include("Jan–Mar 2027 is already closed by Rahul")
end

Then('there is one approved journal') do
  expect(FundLedgerJournal.where(fund_id: @fund.id, status: "approved").pluck(:id)).to eq([pc_close.fund_ledger_journal_id])
end

# ---------- Fund value ----------

When("I note the fund's value") do
  calcs = FundPortfolioCalcs.new(@fund.reload, pc_quarter.last)
  @pc_value = { nca: calcs.net_current_assets_cents, tvpi: lx_ratio("TVPI").value.to_d, paid_in: calcs.collected_cents.to_d }
  expect(@pc_value[:paid_in]).to be_positive
end

Then("the fund's value has risen by {float} lakh, and so has its TVPI") do |lakh|
  rise = FundPortfolioCalcs.new(@fund.reload, pc_quarter.last).net_current_assets_cents - @pc_value[:nca]
  expect(pc_lakh(rise)).to eq(lakh.to_d)
  expect(lx_ratio("TVPI").value.to_d - @pc_value[:tvpi]).to be_within(0.02).of(rise / @pc_value[:paid_in])
end

When("I note both funds' value, ratios, ledger and journals") do
  @pc_before = pc_facts(@growth)
  @pc_debt = pc_facts(@fund)
  # The figures of Alpha Growth Fund's value again, watched
  @pc_loan_reads = []
  watch = ->(*, payload) { @pc_loan_reads << payload[:sql] if payload[:sql].match?(/\bloans\b|\bloan_\w+/) }
  ActiveSupport::Notifications.subscribed(watch, "sql.active_record") { FundPortfolioCalcs.new(Fund.find(@growth.id), pc_quarter.last).then { |calcs| [calcs.tvpi, calcs.rvpi] } }
end

Then("each fund's net current assets are the typed entry alone") do
  entries = [@growth, @fund].map { |fund| AccountEntry.find_by!(fund_id: fund.id, name: "Net Current Assets").amount_cents }
  expect([@pc_before, @pc_debt].pluck(:nca)).to eq(entries)
end

Then("no loan table is read for Alpha Growth Fund's value") { expect(@pc_loan_reads).to eq([]) }

Then("Alpha Growth Fund's value, ratios, ledger and journals are the same as before") { expect(pc_facts(@growth)).to eq(@pc_before) }

# ---------- Distribution and report ----------

When('I choose Distribute interest') { find("#distribute_interest").click }

Then('the distribution form has income {int} and says {string}') do |income, text|
  expect(page).to have_css("#loan_interest_note", text:)
  expect(find("#capital_distribution_income", visible: :all).value.to_d).to eq(income)
end

When('I save the interest distribution') do
  # All fields on one page
  find("[data-form-mode-target='classicModeBtn']").click
  fill_in("capital_distribution_cost_of_investment", with: 0)
  fill_in("capital_distribution_reinvestment", with: 0)
  click_on("Save")
  expect(page).to have_content("Capital distribution was successfully created.")
end

Then('a draft distribution of {float} lakh is made, and Distribute interest is no longer offered') do |lakh|
  distribution = CapitalDistribution.where(fund_id: @fund.id).last
  expect(pc_lakh(distribution.income_cents)).to eq(lakh.to_d)
  expect(distribution.approved).to be(false)
  expect(LoanReceipt.live.distinct.pluck(:capital_distribution_id)).to eq([distribution.id])
  pc_open
  expect(page).to have_css("#loan_report")
  expect(page).to have_no_css("#distribute_interest")
end

When('I download the loan report from {string} to {string}') do |from, to|
  pc_popup("#loan_report") do
    ln_set_date("report_from", from)
    ln_set_date("report_to", to)
    # Fetched with the page's own session, from the form's own address and fields
    bytes = page.evaluate_async_script(<<~JS, find("#loan_report_form"))
      const [form, done] = arguments;
      fetch(form.action + "?" + new URLSearchParams(new FormData(form))).then(r => r.arrayBuffer()).then(b => done(Array.from(new Uint8Array(b))));
    JS
    @pc_report = Roo::Excelx.new(StringIO.new(bytes.pack("C*")))
    find("button[data-bs-dismiss='modal']", text: "Cancel").click
  end
  expect(page).to have_no_css("#loan_period_close_modal.show")
end

Then('its total line is due {float}, received {float}, income {float} and receivable {float} lakh, as on the screen') do |due, received, income, receivable|
  expect(@pc_report.sheets).to eq(["By loan", "By period", "Exceptions"])
  ["By loan", "By period"].each do |name|
    rows = @pc_report.sheet(name).to_a
    line = rows[1].zip(rows.last).to_h
    shown = line.values_at("Due", "Received Of That", "Income", "Interest Receivable").map { |amount| (amount.to_d / 100_000).round(2) }
    expect(shown).to eq([due, received, income, receivable].map(&:to_d)), "#{name}: #{shown}"
  end
end

# ---------- Access (X39) ----------

When('I approve the close by direct request') { browser_submit("post", decide_loan_period_close_path(pc_close), { step: "approve" }) }

Then('the period stays open') do
  expect(page).to have_content("Access Denied")
  expect(pc_close.status).to eq("submitted")
  expect(LoanReceiptPoster.period_closed?(ln_loan, pc_quarter.last)).to be(false)
end

When("I ask for the Period close screen's address") { visit(fund_loan_period_closes_path(@fund)) }
