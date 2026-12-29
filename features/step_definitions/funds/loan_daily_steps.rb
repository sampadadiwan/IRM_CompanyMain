# The morning job, its summary email and the approval notices (features/funds/debt/loan_daily.feature).
# Setup is shared with loan_steps.rb and loan_sample_steps.rb. The job has no screen, so it is run as cron runs it.
# Worked examples H5, H6, H16, H20, H24, E8, E19, E24, E29, E30 — openspec/changes/debt-fund-management/business-rules.md
module LoanDailySteps
  POSITION = %w[outstanding_cents next_due_on next_due_cents overdue_cents oldest_unpaid_on accrued_interest_cents on_account_cents].freeze

  def ln_positions = Loan.order(:id).map { |loan| loan.attributes.slice("id", *POSITION) }

  def ln_mails = ActionMailer::Base.deliveries

  def ln_mails_to(name) = ln_mails.select { |mail| Array(mail.to).include?(ln_user(name).email) }

  def ln_mail_page(name)
    open_email(ln_user(name).email)
    current_email
  end

  # The card at the top of the loan page, read as a user sees it
  def ln_expect_next_due(loan, date, amount = nil)
    visit loan_path(loan)
    card = find("#loan_position .card", text: "Next due")
    expect(card).to have_text(date)
    expect(card).to have_text(amount) if amount
  end
end
World(LoanDailySteps)

Given('no emails have been sent yet') { ln_mails.clear }

Given('{string} has a loan of {int} lent on {string} at {int} with {int} days of grace') do |borrower, amount, from, rate, grace|
  ln_make_loan(borrower, "Loan with grace", amount:, from:, to: (Date.parse(from) >> 36).iso8601, interest: ln_fixed(rate), stage: "approved", extra: { grace_days: grace.to_s })
  ln_lend(ln_loan, amount, from)
end

Given("the loan of {string} can't be worked out") do |borrower|
  broken = ln_loan_of(borrower)
  allow(LoanPositionRefresher).to receive(:call).and_call_original
  allow(LoanPositionRefresher).to receive(:call).with(broken, any_args).and_raise("Broken loan")
  allow(ErrorReport).to receive(:notify)
end

When(/^the morning loan job runs( again)?$/) do |_again|
  @ln_dues_before = LoanDue.maximum(:id)
  LoanDailyJob.perform_now
  @ln_first_positions ||= ln_positions
end

# The firm's own web address is a different site to the test browser, so the link first asks for a sign-in there
When("I follow the {string} link in {word}'s loan email") do |link, name|
  address = ln_mail_page(name).find_link(link, match: :first)[:href]
  visit address
  expect(page).to have_current_path(new_user_session_path)
  # The same page, on the address this browser is signed in to
  visit URI(address).path
end

When('I send new terms of that loan for approval, at {int} from {string}') do |rate, from|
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
  )
end

Then('the loan of {string} is not overdue, with {string} next due on {string}') do |borrower, amount, date|
  loan = ln_loan_of(borrower)
  expect([loan.overdue_cents, loan.oldest_unpaid_on]).to eq([0, nil])
  ln_expect_next_due(loan, date, amount)
end

Then('the loan of {string} is {int} day(s) overdue for {string}, with the next payment due on {string}') do |borrower, days, amount, date|
  loan = ln_loan_of(borrower)
  expect((Time.zone.today - loan.oldest_unpaid_on).to_i).to eq(days)
  expect(FundLedgerFormat.money(loan.overdue_cents, loan.currency)).to eq(amount)
  ln_expect_next_due(loan, date)
end

Then('the run names the loan of {string} as failed, and it is reported') do |borrower|
  loan = ln_loan_of(borrower)
  run = LoanDailyRun.find_by!(entity_id: @fund.entity_id, run_on: Time.zone.today)
  expect(run.failed_loan_ids).to eq([loan.id])
  expect(run.finished_at).to be_present
  expect(ErrorReport).to have_received(:notify).with(an_instance_of(RuntimeError), hash_including(loan_id: loan.id))
end

Then('no payment is written again') { expect(LoanDue.maximum(:id)).to eq(@ln_dues_before) }

Then("the loans' positions are the same as after the first run") { expect(ln_positions).to eq(@ln_first_positions) }

Then('{word} got {int} loan email(s) with the subject {string}') do |name, count, subject|
  expect(ln_mails_to(name).map(&:subject)).to eq([subject] * count)
end

Then('only {int} loan emails were sent') { |count| expect(ln_mails.size).to eq(count) }

Then('nobody was emailed about loans') { expect(ln_mails.map(&:subject)).to eq([]) }

Then("{word}'s loan email lists {int} items, dated {string}") do |name, count, date|
  mail = ln_mail_page(name)
  expect(mail).to have_text(date)
  expect(mail.all("table[border='1'] tbody tr").size).to eq(count)
end

Then("{word}'s loan email says {string}") { |name, text| expect(ln_mail_page(name)).to have_text(text) }

Then('I am on the loan of {string}') do |borrower|
  expect(page).to have_css("h1", text: borrower)
  expect(page).to have_current_path(loan_path(ln_loan_of(borrower)), ignore_query: true)
end

Then('{word} is told in the app {string}') do |name, message|
  ln_sign_in(name)
  visit notifications_path
  click_on(message)
  # Opening the notice opens the loan
  expect(page).to have_css("#loan_position")
end
