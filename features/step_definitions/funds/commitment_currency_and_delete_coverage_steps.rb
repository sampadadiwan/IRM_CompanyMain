# Steps for features/funds/commitments/commitment_currency_and_delete_coverage.feature
# (COMMITMENTS-COV-1..3, 2026-12-08 coverage review). Every When drives the real screen in Playwright.

# Snapshot of the money columns this feature checks, for one commitment.
module CommitmentCurrencyCoverage
  def cc_cov_amounts(commitment)
    commitment.reload
    { folio: commitment.folio_committed_amount_cents.to_i, fund: commitment.committed_amount_cents.to_i,
      call: commitment.call_amount_cents.to_i }
  end

  def cc_cov_fund_totals(fund)
    fund.reload
    { committed: fund.committed_amount_cents.to_i, called: fund.call_amount_cents.to_i,
      collected: fund.collected_amount_cents.to_i }
  end

  def cc_cov_folio(folio_id)
    @fund.capital_commitments.find_by!(folio_id:)
  end
end
World(CommitmentCurrencyCoverage)

Given('I note the committed amounts of folios {string} and {string} and the fund before the currency check') do |from_folio, to_folio|
  @cov_from_cc = cc_cov_folio(from_folio)
  @cov_to_cc = cc_cov_folio(to_folio)
  # The sample data must really be INR -> USD in an INR fund, or the scenario proves nothing
  expect(@fund.currency).to eq("INR")
  expect(@cov_from_cc.folio_currency).to eq("INR")
  expect(@cov_to_cc.folio_currency).to eq("USD")
  @cov_from_before = cc_cov_amounts(@cov_from_cc)
  @cov_to_before = cc_cov_amounts(@cov_to_cc)
  @cov_fund_before = cc_cov_fund_totals(@fund)
  puts "Before: #{from_folio} #{@cov_from_before}, #{to_folio} #{@cov_to_before}, fund #{@cov_fund_before}"
end

When('I transfer {int} percent of folio {string}\'s units to folio {string} from the Fund Units transfer screen') do |percent, from_folio, to_folio|
  from_cc = cc_cov_folio(from_folio)
  cc_cov_folio(to_folio) # the target folio must exist in this fund
  expect(from_cc.total_fund_units_quantity).to be_positive
  @cov_transfers_before = FundUnitTransfer.where(fund_id: @fund.id).count
  @cov_units_before = FundUnit.where(fund_id: @fund.id).count
  # The folio's Fund Units list carries the Transfer button
  visit(fund_units_path(capital_commitment_id: from_cc.id))
  click_link("Transfer")
  expect(page).to have_content("Transfer Fund Units")
  fill_in("transfer_ratio", with: percent)
  fill_in("transfer_date", with: Time.zone.today.iso8601)
  fill_in("price", with: 100)
  fill_in("premium", with: 0)
  # To Folio is a select2: set the underlying select and fire change
  page.execute_script(<<~JS)
    var sel = document.getElementById('to_folio_id');
    sel.value = #{to_folio.to_json};
    sel.dispatchEvent(new Event('change', { bubbles: true }));
    if (window.jQuery) { window.jQuery(sel).trigger('change'); }
  JS
  click_button("Transfer")
  # Either the success redirect or the error redirect back to the form
  expect(page).to have_content("Units transferred successfully").or have_css(".alert, .toast, [role=alert]", wait: 10)
end

Then('the cross-currency transfer is either refused or moves the converted committed amounts') do
  from_after = cc_cov_amounts(@cov_from_cc)
  to_after = cc_cov_amounts(@cov_to_cc)
  fund_after = cc_cov_fund_totals(@fund)
  puts "After: from #{from_after}, to #{to_after}, fund #{fund_after}"

  if page.has_content?("Units transferred successfully", wait: 0)
    # Accepted: half of INR 50,00,00,000 moves. The USD folio gains INR 25,00,00,000 / 80 = USD 31,25,000
    # in folio currency and INR 25,00,00,000 in fund currency (both committed 2023-04-01, rate 80).
    moved_inr_cents = @cov_from_before[:fund] / 2
    expect(from_after[:fund]).to eq(@cov_from_before[:fund] - moved_inr_cents)
    expect(to_after[:folio] - @cov_to_before[:folio]).to be_within(100).of(moved_inr_cents / 80)
    expect(to_after[:fund] - @cov_to_before[:fund]).to be_within(100).of(moved_inr_cents)
    # A transfer moves commitment between folios; the fund's total commitment cannot change
    expect(fund_after[:committed]).to be_within(100).of(@cov_fund_before[:committed])
  else
    # Refused: the message names the currency mismatch and nothing moved
    expect(page).to have_content(/currenc/i)
    expect(FundUnitTransfer.where(fund_id: @fund.id).where.not("status LIKE ?", "Failed%").count)
      .to eq(@cov_transfers_before)
    expect(FundUnit.where(fund_id: @fund.id).count).to eq(@cov_units_before)
    expect(from_after).to eq(@cov_from_before)
    expect(to_after).to eq(@cov_to_before)
    expect(fund_after[:committed]).to eq(@cov_fund_before[:committed])
  end
end

When('I add a {string} adjustment of {string} as of {string} to folio {string} from the commitment adjustment screen') do |type, amount, as_of, folio_id|
  commitment = cc_cov_folio(folio_id)
  @cov_adjustments_before = commitment.commitment_adjustments.count
  # The commitment's Adjustments list links to New, prefilled with this commitment
  visit(new_commitment_adjustment_path('commitment_adjustment[capital_commitment_id]': commitment.id))
  expect(page).to have_content("Amount in #{commitment.folio_currency}")
  fill_in("commitment_adjustment_folio_amount", with: amount)
  select(type, from: "commitment_adjustment_adjustment_type")
  fill_in("commitment_adjustment_as_of", with: as_of)
  fill_in("commitment_adjustment_reason", with: "Coverage top up")
  click_on("Save")
  expect(page).to have_content("Commitment adjustment was successfully created.")
end

Then('folio {string} committed rose by {string} folio cents and {string} fund cents, and so did the fund') do |folio_id, folio_cents, fund_cents|
  commitment = cc_cov_folio(folio_id)
  expect(commitment.commitment_adjustments.count).to eq(@cov_adjustments_before + 1)
  adjustment = commitment.commitment_adjustments.order(:id).last
  expect(adjustment.folio_amount_cents.to_i).to eq(folio_cents.to_i)
  expect(adjustment.amount_cents.to_i).to eq(fund_cents.to_i)
  after = cc_cov_amounts(commitment)
  expect(after[:folio]).to eq(@cov_to_before[:folio] + folio_cents.to_i)
  expect(after[:fund]).to eq(@cov_to_before[:fund] + fund_cents.to_i)
  expect(cc_cov_fund_totals(@fund)[:committed]).to eq(@cov_fund_before[:committed] + fund_cents.to_i)
  # The other folio is untouched
  expect(cc_cov_amounts(@cov_from_cc)).to eq(@cov_from_before)
end

Given('I note the fund totals and folio {string}\'s paid amounts before deleting it') do |folio_id|
  @cov_deleted_cc = cc_cov_folio(folio_id)
  @cov_deleted_amounts = cc_cov_amounts(@cov_deleted_cc)
  # The fund counts only verified remittances as collected
  @cov_deleted_collected = @cov_deleted_cc.capital_remittances.where(verified: true).sum(:collected_amount_cents).to_i
  @cov_fund_before = cc_cov_fund_totals(@fund)
  puts "Before delete: #{folio_id} #{@cov_deleted_amounts}, collected #{@cov_deleted_collected}, fund #{@cov_fund_before}"
  expect(FundUnit.where(capital_commitment_id: @cov_deleted_cc.id).count).to eq(0)
  expect(@cov_deleted_amounts[:call]).to be_positive
  expect(@cov_deleted_collected).to be_positive
end

When('I delete folio {string} from its commitment page') do |folio_id|
  commitment = cc_cov_folio(folio_id)
  path = capital_commitment_path(commitment)
  visit(path)
  find("form.deleteButton[action='#{path}'] [type=submit]").click
  click_on("Proceed")
  expect(page).to have_content("Capital commitment was successfully destroyed.")
end

Then('the fund\'s committed, called and collected totals dropped by exactly folio {string}\'s amounts') do |folio_id|
  expect(CapitalCommitment.exists?(@cov_deleted_cc.id)).to be(false)
  expect(@fund.capital_commitments.where(folio_id:)).to be_empty
  after = cc_cov_fund_totals(@fund)
  puts "After delete: fund #{after}"
  expect(after[:committed]).to eq(@cov_fund_before[:committed] - @cov_deleted_amounts[:fund])
  expect(after[:called]).to eq(@cov_fund_before[:called] - @cov_deleted_amounts[:call])
  expect(after[:collected]).to eq(@cov_fund_before[:collected] - @cov_deleted_collected)
  # And the totals still equal what the remaining folios add up to
  expect(after[:committed]).to eq(@fund.capital_commitments.sum(:committed_amount_cents).to_i)
  expect(after[:collected]).to eq(CapitalRemittance.where(fund_id: @fund.id, verified: true).sum(:collected_amount_cents).to_i)
end

Then('folio {string} is now {int} percent of the fund') do |folio_id, percent|
  expect(cc_cov_folio(folio_id).reload.percentage.to_f).to be_within(0.0001).of(percent)
end
