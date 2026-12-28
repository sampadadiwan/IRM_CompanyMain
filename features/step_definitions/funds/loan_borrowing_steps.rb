# The fund's own borrowing, and compliance limits on loans and borrowing (features/funds/debt/loan_borrowing.feature).
# Setup reuses loan_steps.rb, loan_sample_steps.rb and compliance_world.rb; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
module LoanBorrowingSteps
  def lb_facility(lender) = FundFacility.find_by!(fund_id: @fund.id, lender_name: lender)

  def lb_card(lender) = find("#fund_facility_#{lb_facility(lender).id}")

  # Saves the open popup; it closes when the save goes through, and stays when refused
  def lb_popup(&) = within("#fund_borrowing_modal.show", &)

  def lb_fill_draw(amount, drawn_on, due_on = nil)
    expect(page).to have_css("#fund_borrowing_form")
    ln_set_date("fund_borrowing_drawn_on", drawn_on)
    fill_in("fund_borrowing_amount", with: amount)
    ln_set_date("fund_borrowing_due_on", due_on) if due_on
  end

  def lb_draw!(lender, amount, date, due_on: nil, user: @meera)
    attrs = { drawn_on: Date.parse(date), due_on: due_on && Date.parse(due_on), amount_cents: amount * 100, client_token: SecureRandom.uuid }
    ln_ok(FundBorrowingRecorder.draw(lb_facility(lender), attrs, user:)).record
  end

  def lb_reverse(link, reason)
    link.click
    lb_popup do
      fill_in("reversal_reason", with: reason)
      find("#confirm_reversal").click
    end
    expect(page).to have_no_css("#fund_borrowing_modal.show")
    expect(page).to have_content(reason)
  end

  # A pack of the firm with one limit, attached to the fund, which the firm and Meera can see
  def lb_limit(key, measures, figure, limit)
    entity = @fund.entity
    entity.permissions.set(:enable_compliance)
    entity.save!
    @meera.permissions.set(:enable_compliance)
    @meera.save!
    definition = cmp_described("currency" => "INR", "period_basis" => "fy_apr", "classifications" => ["All funds"], "inputs" => [], "measures" => measures, "duties" => [],
                               "checks" => [{ "key" => key, "name" => key.humanize, "kind" => "limit", "applies_to" => "all", "figure" => figure, "compare" => "lte",
                                              "limit" => limit, "tested" => "continuous", "time_to_fix_days" => 30, "severity" => "breach" }])
    expect(ComplianceDefinitionValidator.call(definition)).to eq([])
    @lb_pack = cmp_attach!(@fund, cmp_entity_pack!(entity, "Alpha loan limits", definition), "All funds")
  end

  # The newest result, opened on its own page
  def lb_result(key, outcome)
    result = ComplianceResult.where(fund_compliance_pack_id: @lb_pack.id, check_key: key).order(:id).last
    expect(result&.outcome).to eq(outcome), (result ? cmp_text(result) : "No result")
    visit compliance_result_path(result)
    expect(page).to have_css("#result_verdict")
  end
end
World(LoanBorrowingSteps)

# ---------- Setup ----------

Given('the fund has the {string} facility {string} of {int}') do |currency, lender, limit|
  FundFacility.create!(fund: @fund, entity_id: @fund.entity_id, lender_name: lender, currency:, limit_cents: limit * 100, user: @meera)
end

Given('{int} was drawn from {string} on {string}, to repay by {string}') { |amount, lender, date, due_on| lb_draw!(lender, amount, date, due_on:) }

Given('the firm limits one borrower to {int}% of what is outstanding') do |pct|
  measures = [{ "key" => "by_borrower", "label" => "Outstanding per borrower", "op" => "sum", "source" => "loans", "field" => "outstanding", "group_by" => "borrower" },
              { "key" => "all_loans", "label" => "Outstanding on all loans", "op" => "sum", "source" => "loans", "field" => "outstanding" }]
  lb_limit("largest_borrower", measures, ["/", "by_borrower", "all_loans"], { "value" => pct, "unit" => "pct" })
end

Given('the firm limits each borrowing to {int} days') do |days|
  measures = [{ "key" => "days_borrowed", "label" => "Days borrowed", "op" => "max", "source" => "fund_borrowings", "field" => "days", "group_by" => "draw", "unit" => "count" }]
  lb_limit("days_borrowed_limit", measures, "days_borrowed", { "value" => days, "unit" => "count" })
end

# ---------- The Borrowing view ----------

When("I open the fund's Borrowing view") do
  visit fund_path(@fund, tab: "loans-tab")
  find("#loan_screen_borrowing").click
  expect(page).to have_css("#fund_borrowing_cards")
end

Then('there is no Borrowing view') do
  expect(page).to have_css("#loan_screens")
  expect(page).to have_no_css("#loan_screen_borrowing")
end

When('I add the facility {string} of {int} from the Overview') do |lender, limit|
  find("#add_facility").click
  lb_popup do
    fill_in("fund_facility_lender_name", with: lender)
    fill_in("fund_facility_limit", with: limit)
    find("#save_facility").click
  end
  expect(page).to have_css("#fund_borrowing_cards")
end

When('I remove the facility {string}') do |lender|
  lb_card(lender).find("a", text: "Change facility").click
  lb_popup { find("#remove_facility").click }
  expect(page).to have_css("#loan_cards")
end

When('I record a draw of {int} from {string} on {string}, to repay by {string}') do |amount, lender, date, due_on|
  lb_card(lender).find("a", text: "Record draw").click
  lb_popup do
    lb_fill_draw(amount, date, due_on)
    find("#save_fund_draw").click
  end
end

When('I fill in a draw of {int} from {string} while Rahul records the same amount') do |amount, lender|
  lb_card(lender).find("a", text: "Record draw").click
  lb_popup do
    lb_fill_draw(amount, Time.zone.today.iso8601)
    lb_draw!(lender, amount, Time.zone.today.iso8601, user: @rahul)
    find("#save_fund_draw").click
  end
end

When('I send the same draw of {int} from {string} twice') do |amount, lender|
  sent = { drawn_on: Time.zone.today.iso8601, amount:, client_token: SecureRandom.uuid }
  2.times { browser_submit("post", fund_facility_fund_borrowings_path(lb_facility(lender)), { fund_borrowing: sent }) }
end

When('I repay {int} with interest {int} on {string}') do |amount, interest, date|
  find("a", text: "Record repayment").click
  lb_popup do
    expect(page).to have_css("#fund_repayment_form")
    ln_set_date("fund_borrowing_repayment_paid_on", date)
    fill_in("fund_borrowing_repayment_amount", with: amount)
    fill_in("fund_borrowing_repayment_interest", with: interest)
    find("#save_fund_repayment").click
  end
  # Saved, or refused inside the popup
  expect(page).to have_css("#borrowing_errors").or have_content("Repayment recorded.")
end

When('I reverse the repayment because {string}') { |reason| lb_reverse(find("[id^='fund_borrowing_repayment_'] a", text: "Reverse"), reason) }

When('I reverse the draw because {string}') { |reason| lb_reverse(find("tr[id^='fund_borrowing_'] > td:last-child a", text: "Reverse"), reason) }

Then('the borrowing popup refuses with {string}') { |message| lb_popup { expect(page).to have_css("#borrowing_errors", text: message) } }

Then('the fund has {int} draw(s)') { |count| expect(FundBorrowing.where(fund_id: @fund.id).count).to eq(count) }

Then('the facility {string} shows {string} limit, {string} drawn and {string} available') do |lender, limit, drawn, available|
  # The page is drawn again after a save
  within("#fund_facility_#{lb_facility(lender).id}") do
    expect(page).to have_css("[data-figure='limit']", text: limit, exact_text: true)
    expect(page).to have_css("[data-figure='drawn']", text: drawn, exact_text: true)
    expect(page).to have_css("[data-figure='available']", text: available, exact_text: true)
  end
end

Then('the borrowing totals are {string} limit, {string} drawn and {string} available') do |limit, drawn, available|
  { "Limit" => limit, "Drawn" => drawn, "Available" => available }.each { |label, amount| expect(page).to have_css("#fund_borrowing_cards .card", text: /#{Regexp.escape(amount)}\s*#{label}/) }
end

Then('the draws from {string} are:') do |lender, table|
  last = table.hashes.last["Status"]
  expect(lb_card(lender)).to have_css("tbody tr td:nth-child(7) .badge", text: last, exact_text: true)
  rows = ln_rows("draws_fund_facility_#{lb_facility(lender).id}").map { |row| row.slice(*table.headers).transform_values { |text| text.lines.first.to_s.strip } }
  expect(rows).to eq(table.hashes)
end

Then("the fund's ledger and holdings are unchanged") do
  expect(AccountEntry.where(fund_id: @fund.id).count).to eq(0)
  expect(PortfolioInvestment.where(fund_id: @fund.id).count).to eq(0)
end

Then("the fund's borrowing doesn't need attention") do
  expect(page).to have_css("#loan_cards")
  expect(page).to have_no_css("[data-kind^='borrowing']")
end

# ---------- Compliance ----------

When("I run the fund's compliance checks") do
  runs = ComplianceRun.where(fund_id: @fund.id).count
  visit fund_compliance_pack_path(@lb_pack)
  find("#run_now_btn").click
  # Run now asks first, in the confirm popup
  within("#confirmModal") { click_on("Proceed") }
  # The answer comes back after the job has run
  expect(page).to have_content("results update when the run finishes")
  expect(ComplianceRun.where(fund_id: @fund.id).count).to eq(runs + 1)
end

Then('the borrower limit is a {string} and its page shows {string} and {string}') do |outcome, first, second|
  lb_result("largest_borrower", outcome)
  [first, second].each { |text| expect(page).to have_content(text) }
end

Then('the borrowing days limit is a {string}') { |outcome| lb_result("days_borrowed_limit", outcome) }

Then('the borrowing days limit is a {string} and its page shows {string} and {string}') do |outcome, first, second|
  lb_result("days_borrowed_limit", outcome)
  [first, second].each { |text| expect(page).to have_content(text) }
end

When('I follow the working to its loans') { visit find("a[href='#{fund_loans_path(@fund)}']", match: :first)[:href] }

# ---------- Access (features/security/debt_fund_isolation.feature) ----------

Given("the fund's borrower limit was checked") do
  steps %(Given the firm limits one borrower to 25% of what is outstanding)
  ComplianceRunOperation.call_safely(fund_id: @fund.id, run_date: Time.zone.today, trigger: "run_now", run_at: Time.current)
  @lb_result = ComplianceResult.where(fund_compliance_pack_id: @lb_pack.id).last
  expect(@lb_result.outcome).to eq("breach"), cmp_text(@lb_result)
end

Given('{word} has no Compliance access') do |name|
  person = ln_user(name)
  person.permissions.unset(:enable_compliance)
  person.save!
end

When("I ask for the result's address") { visit compliance_result_path(@lb_result) }

Then('the result is not shown') do
  expect(page).to have_no_css("#result_verdict")
  expect(page).to have_no_content("Kaveri Logistics")
end

When('I ask for the Borrowing address') { visit fund_fund_facilities_path(@fund) }

When('I send a draw, a repayment, a reversal and a new limit for {string} directly') do |lender|
  facility = lb_facility(lender)
  draw = facility.fund_borrowings.first
  day = Time.zone.today.iso8601
  browser_submit("post", fund_facility_fund_borrowings_path(facility), { fund_borrowing: { drawn_on: day, amount: 100, client_token: "x1" } })
  browser_submit("post", fund_borrowing_fund_borrowing_repayments_path(draw), { fund_borrowing_repayment: { paid_on: day, amount: 100, client_token: "x2" } })
  browser_submit("post", reverse_fund_borrowing_path(draw), { reversal_reason: "Not allowed to" })
  browser_submit("post", change_fund_facility_path(facility), { fund_facility: { lender_name: "Changed", limit: 1 } })
  browser_submit("post", fund_fund_facilities_path(@fund), { fund_facility: { lender_name: "Another", limit: 1, currency: "INR" } })
end

Then('nothing changed on the facility {string}') do |lender|
  facility = FundFacility.where(fund_id: @fund.id).sole
  expect(facility.lender_name).to eq(lender)
  expect(facility.fund_borrowings.pluck(:reversed_at, :repaid_cents)).to eq([[nil, 0]])
end
