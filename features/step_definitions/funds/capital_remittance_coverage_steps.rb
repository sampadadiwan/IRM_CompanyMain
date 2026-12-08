# Coverage review 2026-12-08 (capital calls & remittances): LP visibility of draft-call remittances,
# remittance status after partial/exact/over payment, deleting a verified payment, and a USD folio
# in an INR fund with a fee line. Steps are prefixed "remittance coverage" / "the coverage" so they
# cannot clash with the older capital call steps.

module CapitalRemittanceCoverageHelpers
  # The nth commitment of the fund (1-based, creation order) and its remittance on the current call
  def crcov_remittance(index)
    commitment = @fund.capital_commitments.order(:id).to_a.fetch(index.to_i - 1)
    @capital_call.capital_remittances.find_by!(capital_commitment_id: commitment.id)
  end

  # The value shown next to a label in the remittance show page's Attributes / Financials cards
  def crcov_shown_value(label)
    item = find("li.list-group-item", text: /\A\s*#{Regexp.escape(label)}\b/, match: :first)
    item.find("span.fw-bold").text.strip
  end

  # Text the screens render for an amount in cents of a currency
  def crcov_money(cents, currency)
    money_to_currency(Money.new(cents, currency))
  end
end
World(CapitalRemittanceCoverageHelpers)

# ---------------------------------------------------------------------------------------------
# LP visibility of remittances on a draft (unapproved) call
# ---------------------------------------------------------------------------------------------

When('the investor opens the fund remittances list for remittance coverage') do
  visit(capital_remittances_path(fund_id: @fund.id))
  expect(page).to have_css("turbo-frame#capital_remittances_frame", wait: 15)
end

Then('the remittance coverage list should show the call {string} for the investor folio') do |call_name|
  remittance = @capital_call.capital_remittances.find_by!(investor_id: @investor.id)
  within("turbo-frame#capital_remittances_frame") do
    expect(page).to have_content(call_name)
    expect(page).to have_content(remittance.folio_id)
  end
end

When("the investor opens the remittance coverage remittance page by URL") do
  @crcov_remittance = @capital_call.capital_remittances.find_by!(investor_id: @investor.id)
  visit(capital_remittance_path(@crcov_remittance))
end

Then('the investor sees the remittance coverage remittance page') do
  expect(page).to have_no_content("Access Denied")
  expect(page).to have_css(".show_remittances_#{@crcov_remittance.id}")
  expect(crcov_shown_value("Call Amount")).to eq(crcov_money(@crcov_remittance.call_amount_cents, @fund.currency))
end

# ---------------------------------------------------------------------------------------------
# Payment → verify → status / collected
# ---------------------------------------------------------------------------------------------

# Records a payment of <percent>% of the folio call amount on the remittance page, then verifies
# the remittance from the call's Remittances tab - both through the screens.
When('I record and verify remittance coverage payments:') do |table|
  table.hashes.each do |row|
    remittance = crcov_remittance(row["folio"])
    amount_cents = (remittance.folio_call_amount_cents * row["percent"].to_d / 100).round
    visit(capital_remittance_url(remittance))
    click_on "New Payment"
    fill_in('capital_remittance_payment_folio_amount', with: format("%.2f", amount_cents / 100.0))
    click_on "Save"
    expect(page).to have_content("Capital remittance payment was successfully")

    visit(capital_call_url(@capital_call))
    click_tab("Remittances")
    within("#capital_remittance_#{remittance.id}") do
      click_on "Actions"
      click_on "Verify"
    end
    click_on "Proceed"
    # The verify round trip finishes before the next folio's page is opened
    Timeout.timeout(15) { sleep(0.2) until remittance.reload.verified }
  end
end

Then('the remittance coverage remittance pages should show:') do |table|
  table.hashes.each do |row|
    remittance = crcov_remittance(row["folio"]).reload
    expected_collected = (remittance.folio_call_amount_cents * row["collected_percent"].to_d / 100).round
    visit(capital_remittance_url(remittance))
    expect(crcov_shown_value("Verified")).to eq(row["verified"])
    expect(crcov_shown_value("Status")).to eq(row["status"])
    expect(crcov_shown_value("Collected Amount")).to eq(crcov_money(expected_collected, @fund.currency))
    expect(remittance.status).to eq(row["status"])
    expect(remittance.collected_amount_cents).to eq(expected_collected)
  end
end

Then("the coverage call's collected total should be the sum of the verified payments") do
  @capital_call.reload
  expected = @capital_call.capital_remittances.where(verified: true).sum(:collected_amount_cents)
  expect(expected).to be > 0
  expect(@capital_call.collected_amount_cents).to eq(expected)
  expect(@fund.reload.collected_amount_cents).to eq(expected)
end

# ---------------------------------------------------------------------------------------------
# Deleting a verified payment
# ---------------------------------------------------------------------------------------------

Given('the first remittance is paid in full and verified for remittance coverage') do
  @crcov_remittance = @capital_call.capital_remittances.order(:id).first
  crp = @crcov_remittance.capital_remittance_payments.new(fund_id: @crcov_remittance.fund_id, entity_id: @crcov_remittance.entity_id,
                                                          folio_amount_cents: @crcov_remittance.folio_call_amount_cents,
                                                          payment_date: Time.zone.today)
  expect(CapitalRemittancePaymentCreate.call(capital_remittance_payment: crp).success?).to be(true)
  @crcov_payment = crp
  @crcov_remittance.reload
  expect(CapitalRemittanceVerify.call(capital_remittance: @crcov_remittance).success?).to be(true)
  @crcov_remittance.reload
  # Guard: the money is collected and rolled up before the delete
  @crcov_paid_cents = @crcov_remittance.call_amount_cents
  expect(@crcov_remittance.verified).to be(true)
  expect(@crcov_remittance.status).to eq("Paid")
  expect(@crcov_remittance.collected_amount_cents).to eq(@crcov_paid_cents)
  expect(@capital_call.reload.collected_amount_cents).to eq(@crcov_paid_cents)
  expect(@crcov_remittance.capital_commitment.reload.collected_amount_cents).to eq(@crcov_paid_cents)
end

When('I delete the remittance coverage payment from its page') do
  path = capital_remittance_payment_path(@crcov_payment)
  visit(path)
  find("form.deleteButton[action='#{path}'] [type=submit]").click
  click_on "Proceed"
  expect(page).to have_content("Capital remittance payment was successfully destroyed")
end

Then('the remittance coverage remittance should be unverified with nothing collected') do
  expect(CapitalRemittancePayment.exists?(@crcov_payment.id)).to be(false)
  @crcov_remittance.reload
  visit(capital_remittance_url(@crcov_remittance))
  expect(crcov_shown_value("Verified")).to eq("No")
  expect(crcov_shown_value("Status")).to eq("Pending")
  expect(crcov_shown_value("Collected Amount")).to eq(crcov_money(0, @fund.currency))
  expect(crcov_shown_value("Due Amount")).to eq(crcov_money(@crcov_remittance.call_amount_cents + @crcov_remittance.other_fee_cents, @fund.currency))
  expect(@crcov_remittance.verified).to be(false)
  expect(@crcov_remittance.collected_amount_cents).to eq(0)
end

Then('the remittance coverage call, fund and commitment collected totals should fall to zero') do
  expect(@capital_call.reload.collected_amount_cents).to eq(0)
  expect(@fund.reload.collected_amount_cents).to eq(0)
  expect(@crcov_remittance.capital_commitment.reload.collected_amount_cents).to eq(0)
end

# ---------------------------------------------------------------------------------------------
# USD folio in an INR fund, Percentage of Commitment call with a fee line
# ---------------------------------------------------------------------------------------------

Given('the coverage USD folio of {string} dollars at {string} rupees per dollar with a {string} entry of {string} rupees') do |dollars, rate, fee_name, fee_rupees|
  @crcov_rate = rate.to_d
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "USD", to: "INR", rate: @crcov_rate, as_of: Time.zone.today - 1.year)
  # The reverse leg too: fees convert fund→folio (INR→USD) and look that pair up on its own. Without it the
  # test seed's 2016 INR→USD 0.012 rate is used and the $625 fee comes out as $600.
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "INR", to: "USD", rate: 1 / @crcov_rate, as_of: Time.zone.today - 1.year)
  investor = @fund.entity.investors.last
  @crcov_commitment = FactoryBot.build(:capital_commitment, fund: @fund, entity: @fund.entity, investor:, fund_close: "First Close",
                                                            folio_currency: "USD", commitment_date: Time.zone.today - 6.months,
                                                            orig_folio_committed_amount_cents: dollars.delete(",").to_d * 100)
  result = CapitalCommitmentCreate.call(capital_commitment: @crcov_commitment)
  expect(result.success?).to be(true), "commitment not created: #{@crcov_commitment.errors.full_messages}"
  @crcov_commitment.reload
  # Guard: the folio converts to the fund at the rate
  expect(@crcov_commitment.committed_amount_cents).to eq((dollars.delete(",").to_d * 100 * @crcov_rate).round)

  @crcov_fee_cents = fee_rupees.delete(",").to_d * 100
  AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, capital_commitment: @crcov_commitment,
                       investor_id: @crcov_commitment.investor_id, folio_id: @crcov_commitment.folio_id,
                       name: fee_name, entry_type: "Fees", cumulative: false,
                       reporting_date: Time.zone.today - 10.days, amount_cents: @crcov_fee_cents)
end

When('I create a remittance coverage {string} call of {string} percent with the fee {string} as {string}') do |basis, percent, fee_name, fee_type|
  @crcov_call_name = "FX Call #{SecureRandom.hex(3)}"
  visit(fund_url(@fund))
  click_tab("Calls")
  click_on "New Call"
  click_on "Classic Form"

  fill_in('capital_call_name', with: @crcov_call_name)
  fill_in('capital_call_due_date', with: Time.zone.today + 3.weeks)
  select(basis, from: 'capital_call_call_basis')
  fill_in "capital_call[close_percentages][First Close]", with: percent

  click_on "Add Fees"
  within all(".nested-fields").last do
    select(fee_name, from: "fee_name")
    fill_in("fee_start_date", with: Time.zone.today - 1.year)
    fill_in("fee_end_date", with: Time.zone.today)
    select(fee_type, from: "call_fee_types")
  end
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  click_on "Save"
  expect_capital_call_created(@crcov_call_name)
  @capital_call = CapitalCall.find_by!(name: @crcov_call_name)
end

Then('the coverage USD remittance should be called {string} rupees and {string} dollars including the fee') do |rupees, dollars|
  remittance = nil
  # Generation runs after the call is saved
  10.times do
    remittance = @capital_call.capital_remittances.find_by(capital_commitment_id: @crcov_commitment.id)
    break if remittance

    sleep(0.5)
  end
  expect(remittance).to be_present, "no remittance generated for the USD folio"

  fee_folio_cents = (@crcov_fee_cents / @crcov_rate).round
  expected_call_cents = rupees.delete(",").to_d * 100
  expected_folio_cents = dollars.delete(",").to_d * 100

  # The stored money
  expect(remittance.capital_fee_cents).to eq(@crcov_fee_cents)
  expect(remittance.folio_capital_fee_cents).to eq(fee_folio_cents)
  expect(remittance.computed_amount_cents).to eq(expected_call_cents - @crcov_fee_cents)
  expect(remittance.call_amount_cents).to eq(expected_call_cents)
  expect(remittance.folio_call_amount_cents).to eq(expected_folio_cents)
  expect(remittance.exchange_rate&.rate).to eq(@crcov_rate)

  # What the remittance page shows
  visit(capital_remittance_url(remittance))
  expect(crcov_shown_value("Call Amount")).to eq(crcov_money(expected_call_cents, "INR"))
  expect(crcov_shown_value("Capital Fees")).to eq(crcov_money(@crcov_fee_cents, "INR"))
  expect(crcov_shown_value("Folio Call Amount")).to eq(crcov_money(expected_folio_cents, "USD"))
  expect(page).to have_content("80.0 (USD -> INR)")
end

# Moves the due date into the past without touching the remittances (status is worked out on verify)
Given("the remittance coverage call's due date has passed") do
  @capital_call.reload.update_columns(due_date: Time.zone.today - 7.days)
end
