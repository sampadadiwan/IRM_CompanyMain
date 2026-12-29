# Restructures seen by the close, distributions and ratios (features/funds/debt/loan_parts_together.feature). The loans,
# restructures and closes come from their own step files.
Then('Distribute interest is not offered') do
  # The page is there, so the button's absence means something
  expect(page).to have_css("#loan_report")
  expect(page).to have_no_css("#distribute_interest")
end

When('I record everything {string} owes') do |borrower|
  owed = ln_loan_of(borrower).loan_dues.live.unpaid.to_a.sum(&:unpaid_cents)
  step(%(I record #{(owed / 100).to_i} cash and 0 TDS from "#{borrower}"))
end

Then('undoing the restructure is refused, because {string}') do |reason|
  I18n.with_locale(:en) { expect(LoanCreditEffects::Restructure.undo_refusal(lrs_decision)).to eq(reason) }
  # On the screen too
  lwo_review("Rahul", lrs_decision)
  expect(page).to have_css("#undo_refused", text: reason)
end

Then('another restructure dated {string} is refused, because {string}') do |date, reason|
  rows = { "Choice" => "Forgive part of the loan", "Principal" => "1000000", "Worth" => "46500000" }
  result = I18n.with_locale(:en) { LoanCreditDecider.request(ln_loan, kind: "restructure", user: @meera, attrs: lrs_attrs(date, rows)) }
  expect(result.errors.to_sentence).to include(reason)
end

Given('Jan–Mar 2027 is closed, with the loan valued at 100%') do
  pc_value(ln_loan, 100, pc_quarter.last)
  step("Jan–Mar 2027 is closed")
end

Then('the payment due {string} has interest of {float} lakh') do |date, lakh|
  expect(pc_lakh(ln_loan.loan_dues.live.find_by!(kind: "scheduled", original_on: date).interest_cents)).to eq(lakh.to_d)
end

Then('interest receivable on {string} is still what Jan–Mar 2027 closed with') do |date|
  saved = pc_close.loan_period_figures.find_by!(loan_id: ln_loan.id).receivable_cents
  expect(saved).to be_positive
  now = LoanIncomeStatement.call(ln_loan, from: Date.parse(date), to: Date.parse(date)).total.closing
  expect(now).to be_within(5).of(saved)
end

Then('nothing asks to reopen Jan–Mar 2027 when Apr–Jun 2027 is prepared') do
  quarter = Date.new(2027, 4, 1)..Date.new(2027, 6, 30)
  texts = LoanCloseBuilder.call(@fund, from: quarter.first, to: quarter.last, on: quarter.last).blockers.map(&:text)
  # The new quarter's value may be missing: that isn't about the quarter before
  expect(texts.grep_v(/needs a value/)).to eq([])
end
