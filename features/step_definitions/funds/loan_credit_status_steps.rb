# Watch, Default and back to Performing (features/funds/debt/loan_credit.feature). Setup and people come from
# loan_steps.rb and loan_sample_steps.rb; every When drives the real screen.
# Worked examples H54, H55, H60, E47–E49 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditStatusSteps
  # The popup asked for from the Actions menu of the loan's page
  def lcs_open(borrower, kind)
    visit(loan_path(ln_loan_of(borrower)))
    find("#loan_actions").click
    find("a[href*='loan_credit_decisions/new'][href*='kind=#{kind}']").click
    expect(page).to have_css(".modal.show #loan_#{kind}_summary")
  end

  def lcs_send(borrower, kind, reason)
    within(".modal.show") do
      fill_in("loan_credit_decision[reason]", with: reason)
      click_on("Send for approval")
    end
    expect(page).to have_no_css(".modal.show")
    expect(lcs_decision(borrower, "requested").kind).to eq(kind)
  end

  def lcs_decision(borrower, status) = LoanCreditDecision.find_by!(loan_id: ln_loan_of(borrower).id, status:)
end
World(LoanCreditStatusSteps)

# The sample's value is dated 31/03/2027, which is still to come in December 2026
Given('Orion is lent as in the sample, with no value recorded') { ln_sample_loan("Orion", valued: false) }

When('I ask to mark {string} as Default from {string}, because {string}') do |borrower, date, reason|
  lcs_open(borrower, "default")
  ln_set_date("credit_effective_on", date)
  # The figures are redrawn a moment after the date changes
  expect(page).to have_css("#default_before_after thead", text: date)
  @lcs_shown = find("#loan_default_summary").text
  lcs_send(borrower, "default", reason)
end

Then('the default popup had shown {string}, {string} and {string} reversed') do |unpaid, accrued, total|
  [unpaid, accrued, total].each { |amount| expect(@lcs_shown).to include(amount) }
end

When('I ask for {string} to return to performing, because {string}') do |borrower, reason|
  lcs_open(borrower, "performing")
  lcs_send(borrower, "performing", reason)
end

When('I open the return to performing of {string}') { |borrower| lcs_open(borrower, "performing") }

Then('the status popup warns {string}') { |text| expect(page).to have_css(".modal.show .alert-warning", text:) }

When('Rahul approves the status asked for on {string}') do |borrower|
  decision = lcs_decision(borrower, "requested")
  ln_sign_in("Rahul")
  visit(loan_path(decision.loan))
  find("#loan_tabs a[href='#credit-tab']").click
  find("#review_loan_credit_decision_#{decision.id}").click
  within(".modal.show") { click_on("Approve") }
  expect(page).to have_no_css(".modal.show")
  expect(decision.reload.status).to eq("approved")
end

When('I dismiss the suggested status of {string}, because {string}') do |borrower, reason|
  decision = lcs_decision(borrower, "suggested")
  visit fund_loan_credit_path(@fund)
  find("#loan_watchlist tbody tr", text: borrower).click_on("Dismiss")
  within(".modal.show #loan_credit_review") do
    fill_in("decision_note", with: reason)
    click_on("Dismiss")
  end
  expect(page).to have_no_css(".modal.show")
  expect(decision.reload.status).to eq("dismissed")
end

Then('the Watchlist suggests {string} once for {string}, because {string}') do |label, borrower, reason|
  visit fund_loan_credit_path(@fund)
  expect(page).to have_css("#loan_watchlist tbody tr", text: /#{Regexp.escape(borrower)}.*CapHive suggests #{Regexp.escape(label)}/m, count: 1)
  expect(page).to have_css("#loan_watchlist tbody tr", text: reason, count: 1)
  expect(LoanCreditDecision.open.where(loan_id: ln_loan_of(borrower).id).map(&:label)).to eq([label])
end

Then('the Watchlist no longer lists {string}') do |borrower|
  visit fund_loan_credit_path(@fund)
  expect(page).to have_css("#loan_watchlist")
  expect(page).to have_no_css("#loan_watchlist tr", text: borrower)
end

Then('the credit status of {string} is {string}') { |borrower, label| expect(ln_loan_of(borrower).credit_label).to eq(label) }

Then('the Income tab explains that interest stopped on {string}') do |date|
  expect(page).to have_css("#income-tab [data-income-stop]", text: "Interest hasn’t counted as income since #{date}")
end
