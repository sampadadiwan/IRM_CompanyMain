# The Loans screens of a fund: Overview, Loan book and Dues (features/funds/debt/loan_workspace.feature).
# Setup reuses loan_steps.rb and loan_sample_steps.rb; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2
module LoanWorkspaceSteps
  LOAN_SCREENS = { "Overview" => "overview", "Loan book" => "book", "Dues" => "dues" }.freeze

  # Opens a pill inside the fund page's Loans tab
  def lw_screen(name)
    key = LOAN_SCREENS.fetch(name)
    find("#loan_screen_#{key}").click
    expect(page).to have_css("#loan_screen_#{key}.active")
  end

  def lw_open(fund = @fund)
    visit fund_path(fund, tab: "loans-tab")
    expect(page).to have_css("#loan_cards")
    # Gone after a full page load
    page.execute_script("window.loanPageKept = true")
  end

  def lw_attention
    all("#loan_attention_rows > li", minimum: 1).map do |row|
      cells = row.all(".row > div").to_a
      { "Borrower" => cells[0].find("a").text, "Says" => cells[1].text.lines.first.strip, "Button" => cells[3].text.strip }
    end
  end

  # Column titles without their tooltips
  def lw_dues
    headers = all("#dues thead th", minimum: 1).map { |th| th.text.strip }
    all("#dues tbody tr", minimum: 1).map { |tr| headers.zip(tr.all("td").map { |td| td.text.lines.first.to_s.strip }).to_h }
  end

  def lw_card(label) = find("#loan_cards .card, #loan_due_cards .card", text: /#{Regexp.escape(label)}\s*\z/)

  # The open popup, saved as it comes: it suggests everything late, or the payment chosen
  def lw_save_receipt
    within("#loan_receipt_modal.show") do
      expect(page).to have_css("#loan_receipt_form")
      find("#save_receipt").click
    end
    expect(page).to have_no_css("#loan_receipt_modal.show")
  end

  # Copies of one loan with everything the screens read, written in bulk: the services would take minutes
  def lw_clone_loan(loan, count)
    copy = ->(record, **changes) { record.attributes.slice(*record.class.column_names).except("id").merge(changes.stringify_keys) }
    firm = loan.entity_id
    instruments = (1..count).map { |n| copy.call(loan.investment_instrument, name: "Loan #{n}") }
    InvestmentInstrument.insert_all!(instruments)
    ids = InvestmentInstrument.where(entity_id: firm, name: instruments.pluck("name")).order(:id).ids
    LoanTermsVersion.insert_all!(ids.map { |id| copy.call(loan.active_version, investment_instrument_id: id) })
    AggregatePortfolioInvestment.insert_all!(ids.map { |id| copy.call(loan.aggregate_portfolio_investment, investment_instrument_id: id) })
    holdings = AggregatePortfolioInvestment.where(investment_instrument_id: ids).pluck(:investment_instrument_id, :id).to_h
    Loan.insert_all!(ids.map { |id| copy.call(loan, investment_instrument_id: id, name: "Loan #{id}", borrower_name: "Borrower #{id}", live_key: "#{loan.fund_id}-#{id}", aggregate_portfolio_investment_id: holdings[id]) })
    loans = Loan.where(investment_instrument_id: ids).ids
    LoanDraw.insert_all!(loans.map { |id| copy.call(loan.loan_draws.first, loan_id: id, client_token: SecureRandom.uuid, portfolio_investment_id: nil) })
    LoanDue.insert_all!(loans.flat_map { |id| loan.loan_dues.live.map { |due| copy.call(due, loan_id: id) } })
  end
end
World(LoanWorkspaceSteps)

After { ActiveSupport::Notifications.unsubscribe(@lw_counter) if @lw_counter }

# ---------- Setup ----------

Given('Tara Pharma has repaid its loan in full') do
  loan = ln_make_loan("Tara Pharma", "12% loan", amount: 50_000_000, from: "2026-01-15", to: "2027-01-15", interest: ln_fixed(12), stage: "approved")
  ln_lend(loan, 50_000_000, "2026-01-15")
  ln_pay_dues(loan, loan.loan_dues.live.count)
  loan.update_columns(status: "closed")
  expect(loan.outstanding_cents).to eq(0)
end

Given('{string} has a loan with {int} grace days and a payment due on {string}') do |borrower, grace, due_on|
  start = Date.parse(due_on) << 3
  loan = ln_make_loan(borrower, "Grace loan", amount: 10_000_000, from: start.iso8601, to: (start >> 24).iso8601, interest: ln_fixed(12), stage: "approved", extra: { grace_days: grace.to_s })
  ln_lend(loan, 10_000_000, start.iso8601)
end

Given('every late payment has been received') do
  Loan.where(fund_id: @fund.id).find_each { |loan| ln_pay_dues(loan, loan.loan_dues.live.where(due_on: ..Time.zone.today).count) }
end

Given('Kaveri also borrowed {int}') do |amount|
  loan = ln_make_loan("Kaveri Logistics", "Second loan", amount:, from: "2027-03-01", to: "2030-03-01", interest: ln_fixed(16), stage: "approved")
  ln_lend(loan, amount, "2027-03-01")
end

Given('the fund has {int} loans like it') do |count|
  lw_clone_loan(ln_loan, count - 1)
  expect([Loan.where(fund_id: @fund.id).count, LoanDue.live.where(fund_id: @fund.id).count]).to eq([count, count * 12])
end

# The purchase keeps a link to its rate, so the rate can't be deleted: it becomes one for another currency
When('the dollar rate is no longer known') { ExchangeRate.where(entity_id: @fund.entity_id, from: "USD").update_all(from: "EUR") }

# ---------- Overview ----------

When('I open the loans Overview') { lw_open }

When('I open the Overview by its own address') { visit fund_loan_overview_path(@fund) }

When('I go to the {string} screen') { |name| lw_screen(name) }

When('I go to the {string} screen and back to Overview') do |name|
  lw_screen(name)
  lw_screen("Overview")
end

Then('what needs attention is:') do |table|
  expect(page).to have_css("#loan_attention_rows > li", count: table.hashes.size)
  expect(lw_attention).to eq(table.hashes)
  # The count is of the whole list, whichever pill is open
  expect(find("#loan_attention_count").text.to_i).to be >= table.hashes.size
end

When('I show only the {string} that need attention') { |pill| find("#loan_attention_kinds a", text: pill).click }

Then('the expected and received chart is drawn') { expect(page).to have_css("#loan_months_chart .highcharts-series rect, #loan_months_chart .highcharts-series path", minimum: 5, visible: :all) }

Then('the loan cards show:') do |table|
  table.rows_hash.each { |label, value| expect(page).to have_css("#loan_cards .card", text: /\A\s*#{Regexp.escape(value)}\s*#{Regexp.escape(label)}/) }
end

Then('principal by days late is:') do |table|
  shown = all("#loan_days_late [id^='days_late_'] > div:first-child", minimum: 5).to_h { |row| row.all("span").map { |s| s.text.strip } }
  expect(shown).to eq(table.rows_hash)
end

When('I open the {string} card') { |label| find("#loan_cards a", text: label).click }

When('I record the whole receipt from the row of {string}') do |borrower|
  find("#loan_attention_rows > li", text: borrower).click_on("Record receipt")
  lw_save_receipt
end

Then('{string} no longer needs attention') { |borrower| expect(page).to have_no_css("#loan_attention_rows > li", text: borrower) }

Then('the page was not reloaded') { expect(page.evaluate_script("window.loanPageKept === true")).to be(true) }

Then('{string} needs attention as {string}') { |borrower, text| expect(find("#loan_attention_rows > li", text: borrower)).to have_content(text) }

Then('nothing needs attention, though {string} is within its grace days') do |borrower|
  expect(page).to have_css("#loan_attention", text: "Nothing needs attention")
  expect(page).to have_css("#loans_in_grace", text: borrower)
  # The figure doesn't wait for the grace days
  expect(page).to have_css("#loan_cards .card", text: /₹3,00,000.00\s*Overdue/)
end

Then('Add loan is offered on the Loans screen') { expect(page).to have_css("#add_loan") }

Then('the largest borrower is {string}') { |text| expect(page).to have_css("#largest_borrower", text:) }

Then('the attention list shows {int} rows {string}') do |count, more|
  lw_screen("Overview")
  expect(page).to have_css("#loan_attention_rows > li", count:)
  # The rest is one click away
  find("#loan_attention_more a", text: more).click
  expect(page).to have_css("#loan_attention_rows > li", count: Loan.where(fund_id: @fund.id).count)
end

# ---------- Loan book ----------

Then('the Loan book rows are {string}') do |names|
  expect(page).to have_css("#loans tbody tr", count: names.split(", ").size)
  expect(all("#loans tbody tr td:first-child a").map(&:text)).to eq(names.split(", "))
end

Then('the Loan book shows {string} as {int} days late') do |borrower, days|
  expect(find("#loans tbody tr", text: borrower).all("td").last.text).to eq(days.to_s)
end

When('I show the closed loans') { find("#loan_views a", text: "Closed").click }

# ---------- Dues ----------

When('I open the loans Dues') do
  lw_open
  lw_screen("Dues")
end

When('I open the loans Dues of {string}') do |borrower|
  lw_open
  lw_screen("Dues")
  select(borrower, from: "dues_borrower")
  find("#apply_dues_filter").click
  expect(page).to have_css("#clear_dues_filter")
end

When('I show the dues of {string} from {string} to {string}') do |borrower, from, to|
  select(borrower, from: "dues_borrower")
  ln_set_date("dues_from", from)
  ln_set_date("dues_to", to)
  find("#apply_dues_filter").click
  expect(page).to have_css("#clear_dues_filter")
end

When('I show the {string} dues without filters') do |view|
  find("#clear_dues_filter").click
  expect(page).to have_no_css("#clear_dues_filter")
  find("#loan_due_views a", text: view).click
  expect(page).to have_css("#loan_due_views a.active", text: view)
end

When('I record the whole receipt from the first due') do
  first("#dues tbody tr").click_on("Record receipt")
  lw_save_receipt
end

When('I follow the link to the next 30 days') { find("#next_30_days").click }

Then('the dues listed are:') do |table|
  expect(page).to have_css("#dues tbody tr", count: table.hashes.size)
  expect(lw_dues.map { |row| row.slice(*table.headers) }).to eq(table.hashes)
end

Then('the dues cards and total are {string} due, {string} received and {string} unpaid') do |due, received, unpaid|
  { "Due" => due, "Received" => received, "Unpaid" => unpaid }.each do |label, amount|
    expect(page).to have_css("#loan_due_cards .card", text: /\A\s*#{Regexp.escape(amount)}\s*#{label}/)
  end
  expect(all("#dues tfoot tr:last-child td").map { |td| td.text.strip }[1..3]).to eq([due, received, unpaid])
end

Then('there are no dues for these filters') { expect(page).to have_css("#loan_dues_frame", text: "No payment matches these filters.") }

Then('the downloaded dues are the {int} listed') do |count|
  shown = lw_dues.pluck("Due on")
  # Fetched with the page's own session, from the button's own address
  bytes = page.evaluate_async_script(<<~JS, find("#download_dues")[:href])
    const [href, done] = arguments;
    fetch(href).then(r => r.arrayBuffer()).then(b => done(Array.from(new Uint8Array(b))));
  JS
  sheet = Roo::Excelx.new(StringIO.new(bytes.pack("C*")))
  rows = sheet.parse(headers: true).drop(1)
  expect(rows.size).to eq(count)
  expect(rows.map { |row| row["Due On"].strftime("%d/%m/%Y") }).to eq(shown)
end

# ---------- Budgets ----------

When('I open each Loans screen from the fund page') do
  @lw_queries = Hash.new(0)
  # Rails counts each request's queries; cached ones never reach the database
  @lw_counter = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
    key = payload[:controller].delete_suffix("Controller").underscore
    @lw_queries[key] = [@lw_queries[key], payload[:queries_count].to_i - payload[:cached_queries_count].to_i].max
  end
  lw_open
  lw_screen("Loan book")
  expect(page).to have_css("#loans tbody tr", minimum: 10)
  lw_screen("Dues")
  expect(page).to have_css("#dues tbody tr", count: 25)
end

Then('{string} ran at most {int} queries') do |screen, budget|
  puts "#{screen}: #{@lw_queries[screen]} queries"
  expect(@lw_queries[screen]).to be_between(1, budget)
end

# ---------- Feeder and access ----------

When('I open the Loans tab of a feeder of the fund') do
  feeder = FactoryBot.create(:fund, entity: @fund.entity, name: "Alpha Credit Feeder", currency: "INR", unit_types: "A1", master_fund: @fund)
  lw_open(feeder)
end

Then('nothing can be recorded here') do
  expect(page).to have_css("#loan_screens")
  %w[Record Add Upload].each { |verb| expect(page).to have_no_css("#loans-tab a, #loans-tab button", text: /\A\s*#{verb} /) }
end

Then('the loans are named as those of {string} and nothing can be changed') do |master|
  expect(page).to have_css("#master_loans_note", text: "These are the loans of #{master}")
  steps %(Then nothing can be recorded here)
end

When('I ask for the loans Overview and Dues by address') do
  @lw_seen = [fund_loan_overview_path(@fund), fund_loan_dues_path(@fund), fund_loan_dues_path(@fund, format: :xlsx)].map do |path|
    visit path
    page.text
  end
end

Then('I saw nothing of {string}') do |borrower|
  expect(@lw_seen.size).to eq(3)
  @lw_seen.each { |text| expect(text).not_to include(borrower) }
end
