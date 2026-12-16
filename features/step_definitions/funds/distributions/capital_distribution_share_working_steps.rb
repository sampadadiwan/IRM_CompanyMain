# Steps for the stored share working (D-G1, screen ②) and the totals warning (D-P1, screen ①) of the Support Assistant
# engine fixes — docs/modules/ai/support_assistant_engine_fixes.md §3.
# Used by features/funds/distributions/capital_distributions_create_and_fees.feature.

# The create form, as "I create a Capital Distribution" fills it, but on the Investable Capital Percentage basis and with no
# fee lines (the ICP ledger entries are the share basis here, not fees)
When("I create a Capital Distribution on the Investable Capital Percentage basis {string}") do |args|
  visit(fund_path(@fund))
  @capital_distribution = FactoryBot.build(:capital_distribution, fund: @fund)
  key_values(@capital_distribution, args)
  click_tab("Distributions")
  click_on("New Distribution")
  click_on("Classic Form")

  fill_in 'capital_distribution_title', with: @capital_distribution.title
  select "Investable Capital Percentage", from: "capital_distribution_distribution_on"
  fill_in 'capital_distribution_income', with: @capital_distribution.income.to_d
  fill_in 'capital_distribution_cost_of_investment', with: @capital_distribution.cost_of_investment.to_d
  fill_in 'capital_distribution_reinvestment', with: @capital_distribution.reinvestment.to_d
  fill_in 'capital_distribution_distribution_date', with: @capital_distribution.distribution_date.strftime("%Y-%m-%d")
  click_button 'Save'
  expect(page).to have_content("Capital distribution was successfully created")
  @capital_distribution = CapitalDistribution.last
end

# D-G1 — an ICP ledger entry on one commitment (the first commitment is investor 1)
Given("the commitment of investor {int} has an Investable Capital Percentage entry of {string} percent dated {string}") do |position, percent, date|
  commitment = @fund.capital_commitments.order(:id).to_a.fetch(position - 1)
  @icp_entry = AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, capital_commitment: commitment, investor_id: commitment.investor_id,
                                    folio_id: commitment.folio_id, name: "Investable Capital Percentage", entry_type: "Investable Capital",
                                    reporting_date: Date.parse(date), amount_cents: BigDecimal(percent) * 100)
end

# A uniquely named World module, so the helper cannot clash with top-level methods of other step files
module ShareWorkingWorld
  def share_working_payment(position)
    commitment = @fund.capital_commitments.order(:id).to_a.fetch(position - 1)
    @capital_distribution.reload.capital_distribution_payments.find_by!(capital_commitment_id: commitment.id)
  end
end
World(ShareWorkingWorld)

# D-G1 — the stored working names the entry used, and its exact percentage reproduces the payment's income
Then("the payment of investor {int} should carry a share working that used the Investable Capital Percentage entry of {string} percent") do |position, percent|
  payment = share_working_payment(position)
  breakdown = payment.allocation_breakdown
  expect(breakdown["v"]).to eq(1)
  expect(breakdown["basis"]).to eq("Investable Capital Percentage")
  expect(breakdown["icp_entry"]["id"]).to eq(@icp_entry.id)
  expect(breakdown["fell_back_to_commitment_pct"]).to be(false)
  expect(BigDecimal(breakdown["pct_exact"])).to eq(BigDecimal(percent))
  # pct_exact × the shared total ÷ 100 is the stored income
  expect((BigDecimal(breakdown["of"]["income_cents"]) * BigDecimal(breakdown["pct_exact"]) / 100).round(2)).to eq(payment.income_cents.to_d.round(2))
end

# D-G1 — no entry on or before the date: the commitment percentage, and the working says so
Then("the payment of investor {int} should carry a share working that fell back to the commitment percentage") do |position|
  payment = share_working_payment(position)
  breakdown = payment.allocation_breakdown
  expect(breakdown["icp_entry"]).to be_nil
  expect(breakdown["fell_back_to_commitment_pct"]).to be(true)
  expect(BigDecimal(breakdown["pct_exact"])).to eq(payment.capital_commitment.percentage.to_d)
  expect((BigDecimal(breakdown["of"]["income_cents"]) * BigDecimal(breakdown["pct_exact"]) / 100).round(2)).to eq(payment.income_cents.to_d.round(2))
end

When("I open the payment of investor {int}") do |position|
  visit capital_distribution_payment_path(share_working_payment(position))
end

Then("I should see the share working card with the entry used") do
  within("#distribution_share_working") do
    expect(page).to have_content("How this share was worked out")
    expect(page).to have_content("Entry used")
    expect(page).to have_content("Investable Capital Percentage")
  end
end

Then("I should see the share working card saying the commitment percentage was used") do
  within("#distribution_share_working") do
    expect(page).to have_content("so the commitment percentage")
    expect(page).not_to have_content("Entry used")
  end
end

# D-P1 — Income edited after the payments were made (as the user, so the warning can say who)
Given("the income of the distribution is changed to {string} after the payments were made") do |cents|
  Current.set(user: @user) do
    Audited.audit_class.as_user(@user) { @capital_distribution.reload.update!(income_cents: cents.to_i) }
  end
end

Then("I should see the totals warning with the payments total and the distribution's income") do
  payments_total = @capital_distribution.capital_distribution_payments.sum(:income_cents)
  within("#distribution_totals_warning") do
    expect(page).to have_content("Payments total #{money_to_currency(Money.new(payments_total, @fund.currency), {})} of Income")
    expect(page).to have_content("this distribution's Income is #{money_to_currency(Money.new(@capital_distribution.reload.income_cents, @fund.currency), {})}")
    # The changed-on / by line (an edit audit exists here), in neutral words: payments keep what they were created with
    expect(page).to have_content("Changed on")
    expect(page).to have_content(@user.full_name)
    expect(page).to have_content("Payments keep the amounts they were created with")
    expect(page).not_to have_content("when a distribution is edited")
  end
end

# B2 decision 3 — no edit audit is found: the warning blames nobody, and an ICP basis says what its entries add to
Then("I should see the totals warning without an edit and saying the payment percentages add to {string}") do |total|
  within("#distribution_totals_warning") do
    expect(page).to have_content("Payment percentages add to #{total}")
    expect(page).to have_content("Payments keep the amounts they were created with")
    expect(page).not_to have_content("Changed on")
    expect(page).not_to have_content("when a distribution is edited")
  end
end

# B2 review (decision 11) — the payments are made by a background job: wait until they exist before asserting there is
# no warning, or the check passes just because the payments are not there yet
Then("I should not see the totals warning") do
  Timeout.timeout(Capybara.default_max_wait_time * 3) { sleep 0.2 until @capital_distribution.reload.capital_distribution_payments.exists? }
  visit capital_distribution_path(@capital_distribution)
  expect(page).to have_css("#capital_distribution_#{@capital_distribution.id}_actions")
  expect(page).not_to have_css("#distribution_totals_warning")
end

# B2 decision 11 — a hand edit of the payment's income, as the payment's edit form saves it
Given("the income of the payment of investor {int} is edited by hand to {string}") do |position, cents|
  share_working_payment(position).update_columns(income_cents: cents.to_i)
end

Then("I should see the share working card labelling the income as edited after the payment was created") do
  within("#distribution_share_working") do
    expect(page).to have_content("edited after the payment was created")
    # The edited row shows the amount alone: no "pct of total =" equation for income, the other two rows keep theirs
    income_row = find("tr", text: /\AIncome/)
    expect(income_row).not_to have_content("%")
    expect(find("tr", text: /\AFace value for redemption/)).to have_content("%")
    expect(page).not_to have_content("(TDS)")
    expect(page).to have_content("Fee lines are applied after the share")
  end
end

# B2 decision 11 — a screenshot of the changed element itself, scrolled into view (the page shots left it off-screen)
When("I save a screenshot of the element {string} as {string}") do |selector, name|
  raise "A screenshot needs a browser scenario (not @rack_test)" if Capybara.current_driver == :rack_test

  el = find(selector)
  el.native.scroll_into_view_if_needed
  dir = Rails.root.join("tmp/screens")
  FileUtils.mkdir_p(dir)
  el.native.screenshot(path: dir.join("#{name}.png").to_s)
end

# ── B2 decision 1, 4, 11 — unit prices, partly or not at all priced ─────────────

Given("the fund has the unit types {string}") do |types|
  @fund.update_columns(unit_types: types)
end

# "Series A=100;Series B=" — a unit type with nothing after the = is saved blank, as the form saves it
Given("the distribution's unit prices are {string}") do |spec|
  prices = spec.split(";").to_h { |pair| pair.split("=", 2).map(&:strip).then { |type, price| [type, price.to_s] } }
  @capital_distribution.update_column(:unit_prices, prices)
end

When("the distribution's units are redeemed by the units job and I note the emails sent") do
  @mails_before = ActionMailer::Base.deliveries.size
  FundUnitsJob.perform_now(@capital_distribution.id, "CapitalDistribution", nil, @user.id)
end

Then("no fund unit was saved for the distribution") do
  expect(FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: @capital_distribution.capital_distribution_payment_ids)).not_to exist
end

Then("no fund unit was saved for the distribution and no email was sent") do
  step "no fund unit was saved for the distribution"
  expect(ActionMailer::Base.deliveries.size).to eq(@mails_before)
end

Then("the distribution's journey task {string} should offer the action {string}") do |task, label|
  instance = journey_instance(@capital_distribution)
  result = instance.step_result(journey_position(instance, task)) || {}
  expect(result["action_label"]).to eq(label), result.inspect
end

Then("the distribution's Redeem Units action should be offered") do
  expect(CapitalDistributionPolicy.new(@user, @capital_distribution.reload).redeem_units?).to be(true)
end

Then("the distribution's Redeem Units action should not be offered") do
  expect(CapitalDistributionPolicy.new(@user, @capital_distribution.reload).redeem_units?).to be(false)
end

# E37, D-G5 — no 0-unit row is saved for a payment whose unit type has no price
Then("no fund unit was saved for the payments of {string} in {string}") do |folios, title|
  payments = cda_dist(title).capital_distribution_payments.where(folio_id: cda_folios_in(folios))
  expect(payments).to exist
  expect(FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: payments.select(:id))).not_to exist
end

# ── B2 decision 2, 11 — a unit transfer leaves no share working behind ─────────

# The imported payments carry none; stamp one on the from commitment's, as the job would have stored it
Given("the from commitment's distribution payments carry a share working") do
  from = @fund.reload.capital_commitments.first
  payments = CapitalDistributionPayment.where(capital_commitment_id: from.id)
  expect(payments).to exist
  payments.find_each do |payment|
    payment.update_columns(allocation_breakdown: { "v" => 1, "basis" => "Commitment Percentage", "pct_exact" => payment.percentage.to_s, "as_of" => payment.payment_date.to_s,
                                                   "icp_entry" => nil, "fell_back_to_commitment_pct" => false,
                                                   "of" => { "income_cents" => payment.income_cents.to_s, "cost_of_investment_cents" => payment.cost_of_investment_cents.to_s,
                                                             "reinvestment_cents" => payment.reinvestment_cents.to_s } })
  end
end

Then("no distribution payment of the from or the to commitment carries a share working") do
  ids = [@keep_from_cc.id, @keep_to_cc.id]
  copies = CapitalDistributionPayment.where(capital_commitment_id: @keep_to_cc.id).select { |payment| payment.json_fields["transfer_id"].present? }
  expect(copies).not_to be_empty
  expect(CapitalDistributionPayment.where(capital_commitment_id: ids).where.not(allocation_breakdown: nil)).not_to exist
end
