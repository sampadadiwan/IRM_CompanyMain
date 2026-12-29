# Credit decisions: asking, approving, refusing and where they show (features/funds/debt/loan_credit_base.feature).
# Loans come from loan_sample_steps.rb; every When drives the real screens or sends the request itself.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditBaseSteps
  def lcb_decision = LoanCreditDecision.where(loan_id: Loan.where(fund_id: @fund.id).select(:id)).order(:id).last

  def lcb_attrs(reason) = { effective_on: Time.zone.today, reason: }

  def lcb_open_tab(loan = ln_loan)
    visit loan_path(loan, tab: "credit-tab")
    expect(page).to have_css("#loan_credit_status")
  end

  def lcb_popup(&) = within("#loan_credit_decision_modal.show", &)

  def lcb_popup_gone = expect(page).to have_no_css("#loan_credit_decision_modal.show")
end
World(LoanCreditBaseSteps)

# ---------- Setup ----------

# Priced at face value: the sample price is dated 31/03/2027
Given('Orion has its sample loan at the start of its default') do
  LoanPositionRefresher.call(ln_sample_loan("Orion", valued: false))
end

Given('{string} failed its covenant {string} with {float} against at most {float}') do |borrower, name, value, limit|
  loan = ln_loan_of(borrower)
  covenant = LoanCovenant.create!(loan:, entity_id: loan.entity_id, user: @meera, name:, kind: "figure", compare: "at_most", unit: "x", limit_value: limit, frequency: "quarterly", next_test_on: Date.new(2027, 6, 30))
  covenant.loan_covenant_tests.create!(entity_id: loan.entity_id, user: @meera, test_on: Date.new(2027, 3, 31), result: "breach", value:, limit_used: limit, fix_by: Date.new(2027, 4, 15))
end

Given('Anita asked for Default on the loan, because {string}') do |reason|
  @anita ||= ln_make_user("Anita", "Das", @fund.entity, roles: %i[company_admin])
  ln_ok(ln_request { LoanCreditDecider.request(ln_loan, kind: "default", user: @anita, attrs: lcb_attrs(reason)) })
end

Given('CapHive suggested Watch on the loan for the cause {string}') do |cause|
  expect(LoanCreditDecider.suggest(ln_loan, kind: "watch", cause:, on: Time.zone.today, reason: "30 days overdue")).to be_ok
end

Given('the loan is in default') { ln_loan.update!(credit_status: "default", non_accrual_from: Time.zone.today) }

# ---------- Overview and the Credit screens ----------

When('I choose Review covenant for {string}') do |borrower|
  find("#loan_attention_rows > li[data-kind='covenant_breach']", text: borrower).click_on("Review covenant")
end

Then('the Credit tab of {string} is open') do |borrower|
  expect(page).to have_css("h1", text: borrower)
  expect(page).to have_css("#credit-tab.show #loan_credit_status")
end

When('I open the Credit screen') do
  visit fund_loan_credit_path(@fund)
  expect(page).to have_css("#loan_credit_cards")
end

# ---------- The popup ----------

When('I ask for Default on the loan, because {string}') do |reason|
  ln_visit
  find("#loan_actions").click
  find("#credit_default").click
  lcb_popup do
    fill_in("loan_credit_decision_reason", with: reason)
    find("#send_decision").click
  end
  lcb_popup_gone
end

Then('the decision waits for approval') do
  expect(page).to have_css("#loan_open_decisions .badge", text: "Waiting for approval")
  expect(lcb_decision).to be_requested
end

Then("I can't approve it, because {string}") do |reason|
  find("#review_loan_credit_decision_#{lcb_decision.id}").click
  lcb_popup do
    expect(page).to have_css("#decision_approve_refusal", text: reason)
    expect(page).to have_no_css("#approve_decision")
  end
end

When('I open the Credit tab and review the decision') do
  lcb_open_tab
  find("#review_loan_credit_decision_#{lcb_decision.id}").click
  expect(page).to have_css("#loan_credit_decision_modal.show #loan_credit_review")
end

When('I review the decision and choose Approve') do
  find("#review_loan_credit_decision_#{lcb_decision.id}").click
  lcb_popup do
    expect(page).to have_css("#decision_origin", text: "Asked for by Anita Das")
    find("#approve_decision").click
  end
  lcb_popup_gone
end

When('Rahul approves the decision meanwhile') { ln_ok(ln_request { LoanCreditDecider.approve(lcb_decision, user: @rahul) }) }

When(/^I choose (Approve|Reject) in the popup$/) { |step| lcb_popup { find("##{step.downcase}_decision").click } }

Then('the popup answers {string}') { |text| lcb_popup { expect(page).to have_css("#decision_errors li", text:) } }

When(/^I (reject|dismiss) it in the popup, because "([^"]*)"$/) do |step, reason|
  lcb_popup do
    fill_in("decision_note", with: reason)
    find("##{step}_decision").click
  end
  lcb_popup_gone
end

When('I set Default to be suggested after {int} days') do |days|
  find("#loan_settings").click unless page.has_css?("#loan_credit_decision_modal.show", wait: 0)
  lcb_popup do
    # The browser's own limits would stop the request before the server is asked
    page.execute_script("document.getElementById('loan_setting_form').noValidate = true")
    fill_in("loan_setting_non_accrual_days", with: days)
    find("#save_loan_settings").click
  end
end

Then('the loan settings are refused with {string}') { |text| lcb_popup { expect(page).to have_css("#setting_errors li", text:) } }

# ---------- Direct requests ----------

When('I send {string} for the decision by direct request') do |step|
  browser_submit("post", public_send(:"#{step}_loan_credit_decision_path", lcb_decision), { decision_note: "Sent by hand" })
end

When('I send every step for the decision by direct request') do
  %w[approve reject dismiss withdraw undo].each do |step|
    browser_submit("post", public_send(:"#{step}_loan_credit_decision_path", lcb_decision), { decision_note: "Sent by hand" })
  end
end

When('I ask for Default by direct request') do
  browser_submit("post", loan_loan_credit_decisions_path(ln_loan), { kind: "default", loan_credit_decision: { effective_on: "2027-03-31", reason: "Sent by hand" } })
end

When('I change the loan settings to {int} days by direct request') do |days|
  browser_submit("patch", fund_loan_setting_path(@fund), { loan_setting: { non_accrual_days: days } })
end

When('I ask for the address of the Credit screen') { visit fund_loan_credit_path(@fund) }

Then('the Credit screen is shown, without Settings') do
  expect(page).to have_css("#loan_credit_cards")
  expect(page).to have_no_css("#loan_settings")
end

Then('the Credit screen is refused') do
  expect(page).to have_no_css("#loan_credit_cards")
  expect(page).to have_no_content("Orion Textiles")
end

# ---------- What was saved ----------

Then('the decision is still {string} and the loan is still {string}') do |status, credit_status|
  decision = lcb_decision
  expect([decision.status, decision.loan.credit_status]).to eq([status, credit_status])
  # Free for the next one as soon as it is decided
  expect(decision.open_key.nil?).to be(!decision.open?)
end

Then('the loan has {int} approved decision') { |count| expect(ln_loan.loan_credit_decisions.where(status: "approved").count).to eq(count) }

Then('the loan has no decisions') { expect(LoanCreditDecision.where(loan_id: ln_loan.id).count).to eq(0) }

Then('the loan History says {string}') { |text| expect(ln_loan.audits.pluck(:comment)).to include(text) }

Then("CapHive can't suggest Watch again for the cause {string}") do |cause|
  expect(LoanCreditDecider.suggest(ln_loan, kind: "watch", cause:, on: Time.zone.today, reason: "30 days overdue")).to be_nil
end

Then('CapHive can suggest Watch for the cause {string}, once') do |cause|
  results = Array.new(2) { LoanCreditDecider.suggest(ln_loan, kind: "watch", cause:, on: Time.zone.today, reason: "30 days overdue") }
  expect(results.map(&:nil?)).to eq([false, true])
end

Then('the loan still has {int} draw') { |count| expect(ln_loan.loan_draws.count).to eq(count) }

Then('the fund suggests Default after {int} days') do |days|
  # Saved, or refused and never saved
  expect(page).to have_no_css("#loan_credit_decision_modal.show")
  expect(LoanSetting.for(@fund).non_accrual_days).to eq(days)
end
