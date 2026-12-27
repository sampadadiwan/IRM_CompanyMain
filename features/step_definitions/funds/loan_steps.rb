# Debt fund loans, phase 1 (features/funds/debt/loan_terms.feature, features/security/debt_fund_isolation.feature).
# Setup goes through the services; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
module LoanSteps
  # Table label => how the field is filled, and its id on the terms form
  TERM_FIELDS = {
    "Loan amount" => [:fill, "terms_principal_face_value"], "Starts" => [:date, "terms_issue_on"], "Matures" => [:date, "terms_maturity_on"],
    "Rate type" => [:select, "terms_interest_type"], "Rate" => [:fill, "terms_interest_rate_pct"], "Spread" => [:fill, "terms_interest_spread_pct"],
    "Floor" => [:fill, "terms_interest_floor_pct"], "Cap" => [:fill, "terms_interest_cap_pct"], "Paid" => [:select, "terms_interest_frequency"],
    "Repaid" => [:select, "terms_repayment_type"], "PIK" => [:fill, "terms_interest_pik_rate_pct"], "Weekend" => [:select, "terms_weekend_rule"],
    "Method" => [:select, "terms_interest_method"]
  }.freeze

  def ln_loan = Loan.order(:id).last

  def ln_user(name)
    { "Meera" => @meera, "Rahul" => @rahul, "Dev" => @dev, "Vikram" => @vikram, "Leela" => @leela, "Anita" => @anita, "Outsider" => @outsider, "Advisor" => @advisor }.fetch(name)
  end

  def ln_sign_in(name)
    @user = ln_user(name)
    steps %(
      And I am signed in as the current user
    )
  end

  def ln_make_user(name, last, entity, roles: [])
    user = FactoryBot.create(:user, entity:, first_name: name, last_name: last)
    roles.each { |r| user.add_role r }
    user
  end

  def ln_borrower(name)
    @fund.entity.investors.find_by(investor_name: name) || begin
      company = FactoryBot.create(:entity, name:, entity_type: "Company")
      Investor.create!(investor_entity_id: company.id, investor_name: name, entity_id: @fund.entity_id, category: "Portfolio Company", primary_email: company.primary_email)
    end
  end

  # Each service call is its own "request": the preparer memo is per request, and steps run outside one
  def ln_request
    ApprovalMakerCache.reset
    yield
  end

  def ln_ok(result)
    expect(result.errors).to eq([])
    result
  end

  # A loan prepared by Meera; stage: submitted or approved (by Rahul)
  def ln_make_loan(borrower, name, amount:, from:, to:, interest:, stage:, lines: nil, currency: nil, extra: {})
    loan = Loan.new(fund: @fund, entity_id: @fund.entity_id, name:, currency:, portfolio_company: ln_borrower(borrower))
    expect(ln_request { LoanCreator.call(loan, user: @meera) }).to be(true), loan.errors.full_messages.to_sentence
    version = loan.latest_version
    terms = LoanTerms.normalize(issue_on: from, maturity_on: to, principal: { face_value: amount.to_s }, interest:, repayment: { type: "bullet" }, **extra)
    terms["lines"] = lines if lines
    ln_ok(ln_request { LoanTermsAction.save(version, { terms:, schedule_source: lines ? "uploaded" : "built" }, user: @meera) })
    loan.update!(commitment_cents: amount.to_i * 100)
    ln_ok(ln_request { LoanTermsAction.submit(version, user: @meera) })
    ln_ok(ln_request { LoanTermsAction.approve(version, user: @rahul) }) if stage == "approved"
    loan.reload
  end

  # The loan's first dues, each paid in full on its date
  def ln_pay_dues(loan, count)
    loan.loan_dues.live.first(count).each do |due|
      receipt = loan.loan_receipts.create!(entity_id: loan.entity_id, received_on: due.due_on, cash_cents: due.total_cents, client_token: SecureRandom.uuid, user: @meera)
      receipt.loan_receipt_matches.create!(entity_id: loan.entity_id, loan_due: due, fee_cents: due.fee_cents, interest_cents: due.interest_cents, principal_cents: due.principal_cents)
      due.settle!
    end
    LoanPositionRefresher.call(loan)
    loan.reload
  end

  def ln_lend(loan, amount, date)
    ln_ok(LoanDrawRecorder.call(loan, drawn_on: Date.parse(date), amount_cents: amount * 100, client_token: SecureRandom.uuid, user: @meera))
    loan.reload
  end

  def ln_fixed(rate) = { type: "fixed", rate_pct: rate.to_s, frequency: "quarterly", method: "equal" }

  def ln_set_date(id, value)
    field = find("##{id}")
    field.set(value)
    # The hidden ISO value is copied when the field is left
    field.send_keys(:tab)
  end

  def ln_fill_terms(table)
    find("#less_common summary").click unless page.has_css?("#less_common[open]", wait: 0)
    table.rows_hash.each do |label, value|
      next if value.blank?

      kind, id = TERM_FIELDS.fetch(label)
      case kind
      when :fill then fill_in(id, with: value)
      when :date then ln_set_date(id, value)
      when :select then select(value, from: id)
      end
    end
  end

  def ln_start(name, borrower)
    ln_borrower(borrower)
    visit new_fund_loan_path(@fund)
    select(borrower, from: "loan_portfolio_company_id")
    fill_in("loan_name", with: name)
    find("#loan_next").click
  end

  def ln_visit = visit(loan_path(ln_loan))

  def ln_open_tab(pane, menu: true)
    find("#loan_activity_menu").click if menu
    find("#loan_tabs a[href='##{pane}']").click
    find("##{pane}.show")
  end

  def ln_fill_draw(amount, date)
    ln_visit
    find("#record_draw").click
    within("#loan_draw_modal") do
      ln_set_date("loan_draw_drawn_on", date)
      fill_in("loan_draw_amount", with: amount)
      find("#save_draw").click
    end
  end

  def ln_table(id) = all("##{id} tbody tr", minimum: 1).map { |tr| tr.all("td").map { |td| td.text.strip } }

  def ln_headers(id) = all("##{id} thead th", minimum: 1).map { |th| th.text.strip }

  # Rows as { header => text }
  def ln_rows(id)
    headers = ln_headers(id)
    ln_table(id).map { |cells| headers.zip(cells).to_h }
  end

  # An .xlsx with the payment-list columns, made for this run
  def ln_workbook(rows)
    path = Rails.root.join("tmp/payment_list_#{ENV.fetch('TEST_ENV_NUMBER', 0)}_#{SecureRandom.hex(4)}.xlsx")
    Axlsx::Package.new do |package|
      package.workbook.add_worksheet(name: "Payments") do |sheet|
        sheet.add_row LoanScheduleImport::HEADERS
        rows.each { |row| sheet.add_row row, types: [row.first.is_a?(Date) ? :date : :string, :float, :float, :float] }
      end
      package.serialize(path.to_s)
    end
    (@ln_files ||= []) << path
    path
  end

  # Half-yearly payments; the last ones repay the principal
  def ln_payments(start, count, principal)
    (1..count).map { |i| [start >> (6 * i), 3_000_000, i == count ? principal : 0, 0] }
  end

  def ln_upload(path, amount: nil, starts: nil, from: nil)
    find("#open_payment_list").click
    within("#payment_list_modal") do
      ln_set_date("upload_issue_on", starts) if starts
      fill_in("upload_face_value", with: amount) if amount
      ln_set_date("upload_effective_from", from) if from
      attach_file("payment_list_file", path.to_s)
      find("#upload_payment_list").click
    end
  end
end

World(LoanSteps)

After { Array(@ln_files).each { |path| FileUtils.rm_f(path) } }

# ---------- Setup ----------

Given('Alpha Capital lends from Alpha Credit Fund I') do
  entity = FactoryBot.create(:entity, name: "Alpha Capital", entity_type: "Investment Fund", currency: "INR")
  entity.permissions.set(:enable_debt_funds)
  entity.permissions.set(:enable_fund_portfolios)
  entity.save!
  @meera = ln_make_user("Meera", "Iyer", entity, roles: %i[company_admin approver])
  @rahul = ln_make_user("Rahul", "Rao", entity, roles: %i[company_admin approver])
  @fund = FactoryBot.create(:fund, entity:, name: "Alpha Credit Fund I", currency: "INR", unit_types: "A1")
  @fund.features.set(:enable_loans)
  @fund.save!
  @user = @meera
end

Given('I am working on loans as {word}') do |name|
  # The people only the access scenarios need
  case name
  when "Dev"
    @dev = ln_make_user("Dev", "Shah", @fund.entity, roles: %i[employee])
    access = AccessRight.new(entity_id: @fund.entity_id, owner: @fund, user_id: @dev.id)
    access.permissions.set(:read)
    access.save!
  when "Anita"
    # Edits the fund, but has no Approver role (X4)
    @anita = ln_make_user("Anita", "Das", @fund.entity, roles: %i[company_admin])
  when "Outsider"
    # In the firm, but was never given this fund (phase9-agents.md X-GD)
    @outsider = ln_make_user("Omar", "Khan", @fund.entity, roles: %i[employee])
  when "Advisor"
    # An advisor working inside the firm, who may see the fund itself
    @advisor = ln_make_user("Asha", "Pillai", @fund.entity, roles: %i[employee])
    @advisor.update_columns(advisor_entity_id: FactoryBot.create(:entity, name: "Pillai Advisory", entity_type: "Investor Advisor").id)
    access = AccessRight.new(entity_id: @fund.entity_id, owner: @fund, user_id: @advisor.id)
    access.permissions.set(:read)
    access.save!
  when "Vikram"
    other = FactoryBot.create(:entity, name: "Zenith Ventures", entity_type: "Investment Fund", currency: "INR")
    other.permissions.set(:enable_debt_funds)
    other.save!
    @vikram = ln_make_user("Vikram", "Nair", other, roles: %i[company_admin])
  when "Leela"
    lp = FactoryBot.create(:entity, name: "Leela Family Office", entity_type: "Investor")
    @leela = ln_make_user("Leela", "Menon", lp, roles: %i[investor])
    @leela.update_column(:curr_role, "investor")
    investor = Investor.create!(investor_entity_id: lp.id, investor_name: lp.name, entity_id: @fund.entity_id, category: "LP", primary_email: lp.primary_email)
    InvestorAccess.create!(investor:, entity_id: @fund.entity_id, user: @leela, email: @leela.email, first_name: "Leela", last_name: "Menon", approved: true, granter: @meera)
    AccessRight.create!(entity_id: @fund.entity_id, owner: @fund, access_to_investor_id: investor.id)
  end
  ln_sign_in(name)
end

Given('the fund is a dollar fund') do
  @fund.update_columns(currency: "USD")
end

Given('SOFR is {float}% on {string}') do |rate, date|
  BenchmarkRate.create!(entity_id: @fund.entity_id, benchmark: "SOFR", rate_on: date, rate_pct: rate)
end

Given('{string} has the {word} loan {string} of {int} from {string} to {string} at {int}') do |borrower, stage, name, amount, from, to, rate|
  ln_make_loan(borrower, name, amount:, from:, to:, interest: ln_fixed(rate), stage:)
end

Given('{string} has the approved loan {string} of {int} from {string} to {string} on SOFR plus {float}') do |borrower, name, amount, from, to, spread|
  ln_make_loan(borrower, name, amount:, from:, to:, stage: "approved",
                               interest: { type: "floating", benchmark: "SOFR", spread_pct: spread.to_s, frequency: "quarterly", method: "act360" })
end

Given('{string} has an approved payment list for {int} from {string} with {int} payments') do |borrower, amount, from, count|
  start = Date.parse(from)
  previous = start
  lines = ln_payments(start, count, amount).map do |due, interest, principal, fees|
    line = { "period_from" => previous.iso8601, "due_on" => due.iso8601, "interest" => interest.to_s, "principal" => principal.to_s, "fees" => fees.to_s }
    previous = due
    line
  end
  ln_make_loan(borrower, "Irregular loan", amount:, from:, to: previous.iso8601, interest: {}, stage: "approved", lines:)
end

Given('{int} was lent on {string}') do |amount, date|
  ln_ok(LoanDrawRecorder.call(ln_loan, drawn_on: Date.parse(date), amount_cents: amount * 100, client_token: SecureRandom.uuid, user: @meera))
end

Given('the loan was valued at {int}% of its face value on {string}') do |pct, date|
  loan = ln_loan
  Valuation.create!(owner: loan.portfolio_company, entity_id: loan.entity_id, investment_instrument_id: loan.investment_instrument_id,
                    valuation_date: date, per_share_value_cents: LoanDrawRecorder::UNIT_CENTS[loan.currency] * pct / 100, source: "manual")
end

# Receipts come in phase 2, so the paid state is set here
Given('the first {int} payments are paid') { |count| ln_pay_dues(ln_loan, count) }

Given('{string} has the dollar instrument {string}') do |borrower, name|
  InvestmentInstrument.create!(entity_id: @fund.entity_id, portfolio_company: ln_borrower(borrower), name:, currency: "USD", category: "Unlisted", sub_category: "Debt")
end

Given('the fund already holds {string} of {string}') do |name, borrower|
  ln_hold(@fund, borrower, name, 10_000_000)
end

def ln_hold(fund, borrower, name, amount)
  company = ln_borrower(borrower)
  instrument = InvestmentInstrument.create!(entity_id: fund.entity_id, portfolio_company: company, name:, currency: "INR", category: "Unlisted", sub_category: "Equity")
  purchase = PortfolioInvestment.new(entity_id: fund.entity_id, fund:, portfolio_company: company, portfolio_company_name: borrower, investment_instrument: instrument,
                                     investment_date: Date.new(2026, 4, 1), quantity: 1000, ex_expenses_base_amount_cents: amount * 100)
  expect(PortfolioInvestmentCreate.call(portfolio_investment: purchase)).to be_success
end

Given('Alpha Growth Fund is an equity fund of the same firm, holding {int} of {string}') do |amount, borrower|
  @growth = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha Growth Fund", currency: "INR", unit_types: "A1")
  ln_hold(@growth, borrower, "Equity shares", amount)
end

Given('the fund is open-ended and loans are off') do
  @fund.features.unset(:enable_loans)
  @fund.save!
  EvergreenFundSetting.create!(fund: @fund, entity_id: @fund.entity_id)
end

# ---------- The fund page and the Loan book ----------

When("I open the fund's Portfolio menu") do
  visit fund_path(@fund)
  find("#portfolio_tab_menu").click
end

Then('the Portfolio menu lists {string}') do |names|
  names.split(", ").each { |name| expect(page).to have_css(".dropdown-menu.show a[data-tab-label='#{name}']") }
end

When('I choose Loans from the Portfolio menu') do
  find("#loans_tab").click
  # The tab opens on Overview; the Loan book is its second pill
  find("#loan_screen_book").click
  expect(page).to have_css("#loan_screen_book.active")
end

When('I open the Loans tab') do
  visit fund_path(@fund, tab: "loans-tab")
  find("#loan_screen_book").click
  expect(page).to have_css("#loan_screen_book.active")
end

Then('the Loan book lists {string}') do |text|
  borrower, name = text.split(", ")
  expect(page).to have_css("#loans tbody tr", text: /#{Regexp.escape(borrower)}.*#{Regexp.escape(name)}/m)
end

When('I switch loans {string} on the fund form') do |state|
  open_fund_form_features(@fund)
  state == "on" ? check("fund_features_enable_loans", allow_label_click: true) : uncheck("fund_features_enable_loans", allow_label_click: true)
  click_on("Save")
  expect(page).to have_content("Fund was successfully updated.")
end

Then('the fund page has no Loans') do
  visit fund_path(@growth || @fund)
  expect(page).to have_css("a[href='#portfolio-investments-tab']", visible: :all)
  expect(page).to have_no_css("a[href='#loans-tab']", visible: :all)
end

When('I open Alpha Growth Fund') do
  visit fund_path(@growth)
end

Then('its Portfolio tab shows the holding of {string}') do |borrower|
  find("a[href='#portfolio-investments-tab']").click
  expect(page).to have_css("#portfolio-investments-tab", text: borrower)
end

When('I submit loans as on directly') do
  browser_submit("patch", fund_path(@fund), { fund: { name: @fund.name, features: ["enable_loans"] } })
end

Then('loans are off for the fund') do
  expect(@fund.reload.features.set?(:enable_loans)).to be(false)
end

# ---------- Add loan ----------

When('I start the {string} loan {string} to {string}') do |currency, name, borrower|
  ln_borrower(borrower)
  visit new_fund_loan_path(@fund)
  select(borrower, from: "loan_portfolio_company_id")
  fill_in("loan_name", with: name)
  select(currency, from: "loan_currency")
  find("#loan_next").click
end

Then('the loan is kept in {string}') do |currency|
  expect(page).to have_css("#loan_terms_form", text: "Loan amount (#{currency})")
  expect(ln_loan.currency).to eq(currency)
end

Given('one dollar is {float} rupees on {string}') do |rate, date|
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "USD", to: "INR", rate:, as_of: Date.parse(date))
end

Given('{string} has the approved dollar loan {string} of {int} from {string} to {string} at {int}') do |borrower, name, amount, from, to, rate|
  ln_make_loan(borrower, name, amount:, from:, to:, interest: ln_fixed(rate), stage: "approved", currency: "USD")
end

Then('the Loan book total outstanding is {string}') do |amount|
  expect(page).to have_css("#loan_stats", text: amount)
  expect(page).to have_css("#loans tfoot", text: amount)
end

Then('no money is recorded as lent') do
  expect(LoanDraw.count).to eq(0)
  expect(PortfolioInvestment.where(fund_id: @fund.id).count).to eq(0)
end

When('I start the loan {string} to {string}') do |name, borrower|
  ln_start(name, borrower)
end

When('I add the loan {string} to {string} with these terms:') do |name, borrower, table|
  ln_start(name, borrower)
  expect(page).to have_css("#loan_terms_form")
  ln_fill_terms(table)
end

Then('the plain words say {string}') do |text|
  expect(page).to have_css("#plain_words", text:)
end

When('I go to the next step') do
  find("#terms_next").click
  expect(page).to have_css("#schedule_preview")
end

When('I press Next') do
  find("#terms_next").click
end

When('I save the loan draft') do
  find("#save_draft").click
end

When('I continue with the terms and enter:') do |table|
  find("#continue_terms").click
  expect(page).to have_css("#loan_terms_form")
  ln_fill_terms(table)
end

Then('the terms are refused with {string}') do |message|
  expect(page).to have_css("#terms_errors li", text: message)
end

Then('the schedule has {int} payments') do |count|
  expect(page).to have_css("#schedule_preview tbody tr", count:)
end

Then('the schedule shows:') do |table|
  rows = ln_rows("schedule_preview").index_by { |r| r["#"] }
  table.hashes.each { |want| expect(rows.fetch(want["#"])).to include(want) }
end

Then('the {string} column of the schedule reads {string}') do |column, values|
  # The cell's own figure is its first line; a note may follow it
  expect(ln_rows("schedule_preview").map { |r| r[column].lines.first.to_s.strip }).to eq(values.split(";").map(&:strip))
end

Then('payment {int} has interest {string}') do |number, interest|
  expect(ln_rows("schedule_preview")[number - 1]["Interest"]).to eq(interest)
end

Then('payment {int} is not an estimate, and payment {int} is') do |fixed, estimated|
  rows = ln_rows("schedule_preview")
  expect(rows[fixed - 1]["Due on"]).not_to include("Estimate")
  expect(rows[estimated - 1]["Due on"]).to include("Estimate")
end

When('I send the terms for approval') do
  find("#looks_right").click
  expect(page).to have_css("#who_approves", text: "Rahul Rao")
  find("#submit_terms").click
  expect(page).to have_content("Sent for approval.")
end

When('Rahul approves the terms') do
  ln_sign_in("Rahul")
  ln_visit
  find("#approve_terms").click
  find("#approve_confirm").click
  expect(page).to have_content("Terms approved.")
end

When('Rahul rejects the terms because {string}') do |reason|
  ln_sign_in("Rahul")
  ln_visit
  find("#reject_terms").click
  within("#loan_reject_modal") do
    fill_in("rejection_reason", with: reason)
    find("#reject_confirm").click
  end
  expect(page).to have_content("Terms sent back with your reason.")
end

When('I change the rate to {int} from {string} and Rahul approves it') do |rate, from|
  ln_visit
  find("#loan_actions").click
  click_on("Change terms")
  find("#change_terms_modal.show #change_terms_confirm").click
  expect(page).to have_css("#loan_terms_form")
  ln_set_date("loan_terms_version_effective_from", from)
  fill_in("terms_interest_rate_pct", with: rate)
  find("#terms_next").click
  steps %(
    When I send the terms for approval
    And Rahul approves the terms
  )
end

When("I start a loan with the same borrower and name as Alpha Growth Fund's holding") do
  held = AggregatePortfolioInvestment.find_by!(fund_id: @growth.id)
  ln_start("Equity shares", held.portfolio_company.investor_name)
end

Given('{string} has the approved monthly loan {string} of {int} from {string} to {string} at {int}') do |borrower, name, amount, from, to, rate|
  ln_make_loan(borrower, name, amount:, from:, to:, interest: ln_fixed(rate).merge(frequency: "monthly"), stage: "approved")
end

# Opens Change terms, sets the date and one field, and presses Next
def ln_change_terms(from)
  ln_visit
  find("#loan_actions").click
  click_on("Change terms")
  find("#change_terms_modal.show #change_terms_confirm").click
  expect(page).to have_css("#loan_terms_form")
  ln_set_date("loan_terms_version_effective_from", from)
  yield
  find("#terms_next").click
end

When('I change the payments to {string} from {string}') do |frequency, from|
  ln_change_terms(from) { select(frequency, from: "terms_interest_frequency") }
end

When('I change the loan amount to {int} from {string}') do |amount, from|
  ln_change_terms(from) { fill_in("terms_principal_face_value", with: amount) }
end

When('I try to move the first lending date to {string}') do |date|
  ln_change_terms(date) { ln_set_date("terms_issue_on", date) }
end

Then('the interest in all payments adds up to {int}') do |amount|
  expect(ln_loan.loan_dues.live.sum(&:interest_cents).to_i).to eq(amount * 100)
end

Given('{string} has an approved loan of {int} from {string} to {string} at {int} that must return {int}% a year') do |borrower, amount, from, to, rate, target|
  loan = ln_make_loan(borrower, "Premium loan", amount:, from:, to:, interest: ln_fixed(rate), stage: "approved",
                                                extra: { redemption_premium: { type: "irr", value: target.to_s } })
  expect(loan.loan_dues.live.last.fee_cents).to be_positive
end

Then('the loan returns {int}% a year') do |target|
  loan = ln_loan
  flows = loan.loan_draws.map { |d| [d.drawn_on, -d.amount_cents] } + loan.loan_dues.live.map { |d| [d.due_on, d.total_cents] }
  expect(LoanReturn.pct(flows)).to be_within(0.05).of(target)
end

Then("Alpha Growth Fund's holding is still worth {int}") do |amount|
  expect(AggregatePortfolioInvestment.where(fund_id: @growth.id).sum(:fmv_cents).to_i).to eq(amount * 100)
end

When('I approve the terms myself') do
  ln_visit
  find("#approve_terms").click
  find("#approve_confirm").click
  expect(page).to have_content("Terms approved.")
end

When('I send the approval directly') do
  browser_submit("post", approve_loan_terms_version_path(ln_loan.latest_version))
end

Then('the loan is still waiting for approval') do
  expect(ln_loan.latest_version.status).to eq("submitted")
end

# ---------- Payment list ----------

When('I upload a payment list for {int} from {string} with {int} payments') do |amount, starts, count|
  ln_upload(ln_workbook(ln_payments(Date.strptime(starts, "%d/%m/%Y"), count, amount)), amount:, starts:)
end

When('I upload the payment list with missing principal') do
  ln_upload(ln_workbook(ln_payments(Date.new(2027, 4, 15), 5, 75_000_000)), amount: 80_000_000, starts: "15/04/2027")
end

# Row 4 of the file is its third payment
When('I upload the payment list with a bad date') do
  rows = ln_payments(Date.new(2027, 4, 15), 5, 80_000_000)
  rows[2][0] = "31/02/2028"
  ln_upload(ln_workbook(rows), amount: 80_000_000, starts: "15/04/2027")
end

When("I upload a new list from the 4th payment's date with {int} payments, and Rahul approves it") do |count|
  from = ln_loan.loan_dues.live[3].due_on
  ln_visit
  find("#loan_actions").click
  click_on("Change terms")
  find("#change_terms_modal.show #change_terms_confirm").click
  rows = (0...count).map { |i| [from >> (6 * i), 2_000_000, i == count - 1 ? 80_000_000 : 0, 0] }
  ln_upload(ln_workbook(rows), from: from.strftime("%d/%m/%Y"))
  # The preview is the whole schedule: the 3 payments before the list's date stay, then the list
  expect(page).to have_css("#schedule_preview tbody tr", count: 3 + count)
  steps %(
    When I send the terms for approval
    And Rahul approves the terms
  )
end

Then('the upload says {string}') do |message|
  expect(page).to have_css("#payment_list_errors li", text: message)
end

Then('no payment list was saved') do
  expect(ln_loan.latest_version.terms["lines"]).to be_nil
end

# ---------- The loan page ----------

When('I open the loan') { ln_visit }

Then('the loan is {string}') do |label|
  expect(page).to have_css("h1 .badge", text: label)
end

Then('the terms show version {int} {string}, approved by {string}') do |number, status, person|
  find("#loan_tabs a[href='#terms-tab']").click
  expect(page).to have_css("#loan_versions tr", text: /#{number}.*#{status}.*#{person}/m)
end

Then('version 1 can no longer be edited') do
  expect(page).to have_no_css("#continue_terms")
  visit edit_loan_terms_version_path(ln_loan.latest_version)
  expect(page).to have_no_css("#loan_terms_form")
end

Then('I am not offered Approve') do
  expect(page).to have_css("#approve_refusal", text: "Only users with the Approver role can approve terms")
  expect(page).to have_no_css("#approve_terms")
end

Then('I am not offered Record draw') { expect(page).to have_no_css("#record_draw") }

Then('Record draw is no longer offered') { expect(page).to have_no_css("#record_draw") }

Then('the loan has {int} payments') do |count|
  expect(page).to have_css("#loan_dues tbody tr", count:)
end

Then('the first {int} payments are still {string}') do |count, status|
  ln_rows("loan_dues").first(count).each { |row| expect(row["Status"]).to include(status) }
end

Then('the payment due {string} is {string} for {string}') do |date, status, amount|
  row = find("#loan_dues tbody tr", text: date)
  expect(row).to have_content(status)
  expect(row).to have_content(amount)
end

Then('the payments show:') do |table|
  # The date is the cell's first line; a fee or added interest may be noted under it
  rows = ln_rows("loan_dues").each { |r| r["Due on"] = r["Due on"].lines.first.to_s.strip }.index_by { |r| r["Due on"] }
  table.hashes.each { |want| expect(rows.fetch(want["Due on"])).to include(want) }
end

Then('the loan shows Outstanding {string} and Left to lend {string}') do |outstanding, left|
  within("#loan_position") do
    expect(page).to have_css(".card", text: /#{Regexp.escape(outstanding)}\s*Outstanding/)
    expect(page).to have_css(".card", text: /#{Regexp.escape(left)}\s*Left to lend/)
  end
end

Then("the loan's value is {string}") do |value|
  expect(page).to have_css("#loan_position .card", text: /#{Regexp.escape(value)}\s*Value/)
end

When('I record SOFR at {float} for {string}') do |rate, date|
  visit fund_benchmark_rates_path(@fund)
  select("SOFR", from: "benchmark_rate_benchmark")
  ln_set_date("benchmark_rate_rate_on", date)
  fill_in("benchmark_rate_rate_pct", with: rate)
  find("#save_rate").click
  expect(page).to have_content(/Rate (saved|corrected)\./)
end

# ---------- Draws ----------

When('I record a draw of {int} on {string}') do |amount, date|
  before = LoanDraw.count
  ln_fill_draw(amount, date)
  expect(page).to have_content("Draw recorded.")
  expect(LoanDraw.count).to eq(before + 1)
end

When('I try to record a draw of {int} on {string}') do |amount, date|
  ln_fill_draw(amount, date)
end

# A double click sends the same form twice, with the same token (E4)
When('I save the same draw of {int} twice') do |amount|
  ln_visit
  token = find("#loan_draw_form input[name='loan_draw[client_token]']", visible: :all).value
  2.times { browser_submit("post", loan_loan_draws_path(ln_loan), { loan_draw: { client_token: token, drawn_on: "2027-04-16", amount: } }) }
end

When('I send a draw of {int} directly') do |amount|
  browser_submit("post", loan_loan_draws_path(ln_loan), { loan_draw: { client_token: SecureRandom.uuid, drawn_on: "2027-03-31", amount: } })
end

Then('the draw is refused with {string}') do |message|
  expect(page).to have_css("#draw_errors li", text: message)
end

Then('the correction is refused with {string}') { |message| expect(page).to have_css("[id^='correct_form'] #correct_errors li", text: message) }

Then('nothing was lent') do
  expect(LoanDraw.count).to eq(0)
  expect(PortfolioInvestment.where(fund_id: @fund.id).count).to eq(0)
end

Then(/^the holding has (\d+) purchases?, for (\d+)$/) do |count, amount|
  holding = ln_loan.aggregate_portfolio_investment
  expect(holding.portfolio_investments.count).to eq(count.to_i)
  expect(holding.bought_amount_cents.to_i).to eq(amount.to_i * 100)
end

Then('the holding page opens the loan') do
  visit aggregate_portfolio_investment_path(ln_loan.aggregate_portfolio_investment)
  find("#open_loan").click
  expect(page).to have_current_path(loan_path(ln_loan))
end

Then('I can open the holding from there') do
  click_on("Open the holding")
  expect(page).to have_current_path(%r{/aggregate_portfolio_investments/\d+})
end

# ---------- A loan's purchase on the investment screens (X20) ----------

def ln_purchase = ln_loan.loan_draws.last.portfolio_investment

When('I open the purchase the draw made') { visit portfolio_investment_path(ln_purchase) }

Then('the purchase offers no Edit, Delete or Conversion, and links to the loan') do
  %w[edit delete conversion].each { |action| expect(page).to have_no_css("#portfolio_investment_#{action}_btn", visible: :all) }
  expect(page).to have_css("#loan_purchase_note a[href='#{loan_path(ln_loan)}']", text: "Open loan")
end

When('I try to edit and delete the purchase by direct request') do
  purchase = ln_purchase
  browser_submit("patch", portfolio_investment_path(purchase), { portfolio_investment: { ex_expenses_base_amount: 5, quantity: 1 } })
  expect(page).to have_content("Access Denied")
  browser_submit("delete", portfolio_investment_path(purchase))
  expect(page).to have_content("Access Denied")
end

When("I open the loan's holding") { visit aggregate_portfolio_investment_path(ln_loan.aggregate_portfolio_investment) }

When('I try to delete the holding by direct request') do
  browser_submit("delete", aggregate_portfolio_investment_path(ln_loan.aggregate_portfolio_investment))
  expect(page).to have_content("Access Denied")
end

When("I open Alpha Growth Fund's purchase") { visit portfolio_investment_path(PortfolioInvestment.find_by!(fund_id: @growth.id)) }

Then('the purchase offers Edit and Delete, with no loan note') do
  expect(page).to have_css("#portfolio_investment_edit_btn")
  expect(page).to have_css("#portfolio_investment_delete_btn")
  expect(page).to have_no_css("#loan_purchase_note")
end

# ---------- Correct draw and the Change terms popup (H32-H34, X26) ----------

# Opens Correct beside the only draw and fills the reason; the block fills the rest
def ln_correct_draw(reason)
  draw = ln_loan.loan_draws.last
  ln_visit
  within("#loan_draw_#{draw.id}") { click_on("Correct") }
  within("#correct_loan_draw_#{draw.id}.show") do
    find("#correct_reason_#{draw.id}").set(reason)
    yield draw
  end
end

When('I correct the draw to {int} on {string}, because {string}') do |amount, date, reason|
  ln_correct_draw(reason) do |draw|
    find("#correct_amount_#{draw.id}").set(amount)
    find("#correct_drawn_on_#{draw.id}").set(date).send_keys(:tab)
    click_on("Save correction")
  end
end

When('I remove the draw, because {string}') { |reason| ln_correct_draw(reason) { click_on("Remove draw") } }

Then('the fund holds nothing of this loan') do
  expect(PortfolioInvestment.where(investment_instrument_id: ln_loan.investment_instrument_id).count).to eq(0)
  expect(AggregatePortfolioInvestment.where(investment_instrument_id: ln_loan.investment_instrument_id).count).to eq(0)
end

Then("the loan's History shows {string}") do |text|
  ln_visit
  ln_open_tab("history-tab")
  # Each entry opens to its old and new values
  within("#history-tab") do
    all(".audit-trail-toggle", minimum: 1).each(&:click)
    expect(page).to have_content(text)
  end
end

When('I choose Change terms') do
  ln_visit
  find("#loan_actions").click
  click_on("Change terms")
end

Then('the popup says what changes, what stays, and what to use instead') do
  within("#change_terms_modal.show") do
    ["Nothing changes until it is approved", "What was lent stays the same", "choose Correct beside the draw", "Cancel, then choose Actions, Restructure"].each { |text| expect(page).to have_content(text) }
  end
end

Then('nothing has changed on the loan yet') { expect(ln_loan.loan_terms_versions.count).to eq(1) }

# ---------- Activity ----------

When('I add the task {string} on the loan') do |details|
  ln_visit
  pane = ln_open_tab("tasks-tab")
  pane.click_on("New Task", match: :first)
  find(TASK_FORM_EDITOR, wait: 15).set(details)
  find("#task_form").click_on("Save")
  # The form goes once it is saved; until then its own text would match below
  expect(page).to have_no_css(TASK_FORM_EDITOR)
  expect(page).to have_css("#tasks-tab", text: details)
end

Then('my tasks show {string} for the loan') do |details|
  task = Task.order(:id).last
  expect(task.owner).to eq(ln_loan)
  visit tasks_path
  expect(page).to have_content(details)
end

When('I add the note {string} on the loan') do |details|
  ln_visit
  ln_open_tab("notes-tab").click_on("New Note")
  find("#note_details", wait: 15).set(details)
  click_on("Save")
end

Then("the loan's notes show {string}") do |details|
  expect(page).to have_css("#notes_table_body", text: details)
  expect(Note.order(:id).last.owner).to eq(ln_loan)
end

When('I add the event {string} on the loan') do |title|
  ln_visit
  pane = ln_open_tab("calendar-tab")
  pane.find(".event-month__day.is-today").find("a.event-add", visible: :all).click
  within(event_popup) do
    fill_in "Title", with: title
    click_button "Save"
  end
  expect(page).to have_css(".event-chip", text: title)
end

Then("the firm's calendar has {string} for the loan") do |title|
  event = Event.order(:id).last
  expect([event.title, event.owner]).to eq([title, ln_loan])
  visit events_path(date: event.start_time.to_date.iso8601)
  expect(page).to have_css(".event-chip", text: title)
end

When('I upload the loan agreement on the loan') do
  ln_visit
  ln_open_tab("docs-tab")
  @document = Document.new(name: "Loan agreement")
  steps %(
    When I fill and submit the new document page
  )
end

Then("the agreement is in the loan's own folder") do
  document = Document.order(:id).last
  expect(document.owner).to eq(ln_loan)
  expect(document.folder).to eq(ln_loan.document_folder)
  expect(document.folder.full_path).to include("/Loans/")
end

# ---------- Access ----------

When("I ask for the loan's address") { visit loan_path(ln_loan) }

When("I ask for the Loans screen's address") { visit fund_loans_path(@fund) }

Then('I am refused and see nothing of {string}') do |borrower|
  expect(page).to have_no_content(borrower)
  expect(page).to have_no_css("#loan_dues")
end

When('I add a note to the loan by direct request') do
  browser_submit("post", notes_path, { note: { owner_id: ln_loan.id, owner_type: "Loan", entity_id: ln_loan.entity_id, details: "Hello" } })
end

Then('the loan has no notes') { expect(Note.where(owner_type: "Loan").count).to eq(0) }
