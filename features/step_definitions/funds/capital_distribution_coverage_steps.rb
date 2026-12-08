# Steps for the 2026-12-08 distribution coverage review (DIST-COV-* scenarios):
#   features/funds/distributions/distribution_lp_draft_visibility.feature
#   features/funds/distributions/distribution_payment_completion_and_fees.feature
#   features/funds/distributions/distribution_foreign_folio.feature
#   features/api/distribution_payment_move_api.feature
# Amounts in the feature files are major units; the models work in cents.

# Helpers live in a uniquely named World module so they cannot clash with top-level step-file methods
module DistributionCoverageWorld
  # A money amount exactly as the app renders it (same helper the views use)
  def dcov_money(major, currency)
    money_to_currency(Money.new(BigDecimal(major.to_s) * 100, currency), {})
  end

  # The LP's own payment on the distribution with this title
  def dcov_lp_payment(title)
    distribution = @fund.capital_distributions.find_by!(title:)
    distribution.capital_distribution_payments.find_by!(investor_id: @investor.id)
  end

  # The value beside a label in the payment page's Financials card (_show.html.erb: Gross/Net Payable, Folio Amount)
  def dcov_payment_field(label)
    find(:xpath, "//li[span[contains(@class,'text-muted') and normalize-space(.)='#{label}']]/span[contains(@class,'fw-bold')]")
  end

  # Every figure the payment move must not disturb: each distribution's roll-ups, each fund's and
  # each commitment's distribution amounts, and each distribution's payment count
  def dcov_distribution_totals
    distributions = CapitalDistribution.where(id: api_ids.values_at(:q1_payout, :q2_payout, :beta_payout)).order(:id)
    fund_ids = distributions.map(&:fund_id).uniq
    {
      distributions: distributions.map do |d|
        [d.id, d.gross_amount_cents.to_i, d.distribution_amount_cents.to_i, d.completed_distribution_amount_cents.to_i,
         d.capital_distribution_payments.count]
      end,
      funds: Fund.where(id: fund_ids).order(:id).pluck(:id, :distribution_amount_cents).map { |id, c| [id, c.to_i] },
      commitments: CapitalCommitment.where(fund_id: fund_ids).order(:id).pluck(:id, :distribution_amount_cents).map { |id, c| [id, c.to_i] }
    }
  end
end
World(DistributionCoverageWorld)

# ── DIST-COV-1/2: an LP sees their own payment, before and after approval (decided 2026-12-08) ──

Then("the LP distribution list shows {string}") do |shown|
  within("#collapseDistributions") { expect(page).to have_content(shown) }
end

When("the LP opens their payment of {string} by its URL") do |title|
  @dcov_payment = dcov_lp_payment(title)
  visit capital_distribution_payment_path(@dcov_payment)
end

Then("the LP should see the net payable of their payment of {string}") do |title|
  payment = dcov_lp_payment(title)
  expect(payment.net_payable_cents).to be_positive
  expect(dcov_payment_field("Net Payable")).to have_text(money_to_currency(payment.net_payable, {}))
end

# ── DIST-COV-3/4: Mark Payment Completed on one payment ──────────────────────

# Drives the payment page's Actions > Mark Payment Completed. If the action is not offered the attempt
# ends there (that is one acceptable fix); if it is, it is clicked and confirmed, and the server answers.
When("I try to mark the first payment of the distribution completed from its page") do
  @dcov_payment = @capital_distribution.capital_distribution_payments.order(:id).first
  expect(@dcov_payment).to be_present
  visit capital_distribution_payment_path(@dcov_payment)
  expect(page).to have_css("span.text-muted", exact_text: "Net Payable") # page loaded
  # The payment's own Actions dropdown is the one holding Mark Payment Completed (the page has another)
  if page.has_button?("Mark Payment Completed", visible: :all, wait: 3)
    menu = find_button("Mark Payment Completed", visible: :all).ancestor(".dropdown-menu", visible: :all)
    menu.find(:xpath, "preceding-sibling::button[contains(@class, 'dropdown-toggle')]").click
    click_on("Mark Payment Completed")
    within("#confirmModal") { click_on("Proceed") }
    expect(page).to have_text(/Access Denied|Capital distribution payment (was successfully|could not be) updated/, wait: 30)
  end
end

Then("that distribution payment should not be completed") do
  expect(@dcov_payment.reload.completed).to be(false)
end

Then("that distribution payment should be completed") do
  expect(@dcov_payment.reload.completed).to be(true)
end

Then("the distribution's completed amount should be {int}") do |amount|
  expect(@capital_distribution.reload.completed_distribution_amount_cents.to_i).to eq(amount * 100)
end

Then("the distribution's completed amount should equal that payment's net payable") do
  net = @dcov_payment.reload.net_payable_cents
  expect(net).to be_positive
  expect(@capital_distribution.reload.completed_distribution_amount_cents).to eq(net)
end

# ── DIST-COV-5: Recompute Fees after a fee line is added ─────────────────────

Given("there is an approved distribution {string} of income {int} dated {string} with a {string} fee line for {string}") do |title, income, date, fee_type, ae_name|
  date = Date.parse(date)
  @capital_distribution = FactoryBot.build(:capital_distribution, fund: @fund, entity: @fund.entity, title:,
                                                                  income_cents: income * 100, cost_of_investment_cents: 0,
                                                                  reinvestment_cents: 0, distribution_date: date, approved: true)
  # Fee window covers the AEs dated 2026-06-01
  @capital_distribution.distribution_fees.build(name: ae_name, fee_type:, start_date: date - 2.months, end_date: date)
  @capital_distribution.save!
  # Payments are generated inline on create (after_create_commit), one per commitment
  expect(@capital_distribution.capital_distribution_payments.count).to eq(@fund.capital_commitments.count)
end

Then("every payment of the distribution should have a net payable of {int}") do |amount|
  payments = @capital_distribution.capital_distribution_payments
  expect(payments.count).to be_positive
  payments.each { |p| expect(p.net_payable_cents.to_i).to eq(amount * 100), "folio #{p.folio_id}" }
end

When("I add an {string} fee line for {string} on the distribution's edit form") do |fee_type, ae_name|
  date = @capital_distribution.distribution_date
  visit edit_capital_distribution_path(@capital_distribution)
  click_on("Classic Form")
  click_link("Add Account Entries")
  within all(".nested-fields").last do
    select ae_name, from: "fee_name"
    fill_in "fee_start_date", with: (date - 2.months).strftime("%Y-%m-%d")
    fill_in "fee_end_date", with: date.strftime("%Y-%m-%d")
    select fee_type, from: "fee_type"
  end
  click_button("Save")
  expect(page).to have_current_path(capital_distribution_path(@capital_distribution), wait: 30)
  expect(@capital_distribution.reload.distribution_fees.where(fee_type:, name: ae_name).count).to eq(1)
end

Then("every payment of the distribution should show a net payable of {int} on its page") do |amount|
  payments = @capital_distribution.capital_distribution_payments.order(:id)
  expect(payments.count).to be_positive
  payments.each do |payment|
    expect(payment.reload.net_payable_cents.to_i).to eq(amount * 100), "folio #{payment.folio_id}"
    visit capital_distribution_payment_path(payment)
    expect(dcov_payment_field("Net Payable")).to have_text(dcov_money(amount, @fund.currency))
  end
end

Then("the distribution's net payable total should be {int}") do |amount|
  expect(@capital_distribution.reload.distribution_amount_cents.to_i).to eq(amount * 100)
end

# ── DIST-COV-6: foreign-currency folio ──────────────────────────────────────

When("I create a distribution on the Classic Form with income {int} dated {string}") do |income, date|
  visit(fund_path(@fund))
  click_tab("Distributions")
  click_on("New Distribution")
  click_on("Classic Form")
  fill_in "capital_distribution_title", with: "FX Payout"
  fill_in "capital_distribution_income", with: income
  fill_in "capital_distribution_cost_of_investment", with: 0
  fill_in "capital_distribution_reinvestment", with: 0
  fill_in "capital_distribution_distribution_date", with: date
  click_button "Save"
  expect(page).to have_content("Capital distribution was successfully created")
  @capital_distribution = @fund.capital_distributions.find_by!(title: "FX Payout")
end

When("I open the folio's payment of that distribution") do
  payments = @capital_distribution.capital_distribution_payments
  expect(payments.count).to eq(1)
  @dcov_payment = payments.first
  visit capital_distribution_payment_path(@dcov_payment)
end

Then("the payment page should show a net payable of {int} {string}") do |amount, currency|
  expect(dcov_payment_field("Net Payable")).to have_text(dcov_money(amount, currency))
end

Then("the payment page should show a folio amount of {int} {string}") do |amount, currency|
  expect(dcov_payment_field("Folio Amount")).to have_text(dcov_money(amount, currency))
end

# ── DIST-COV-7/8/9: moving a payment over the JSON API ──────────────────────

Given("my fund has the approved distributions {string} and {string} for the payment move check") do |first, second|
  [[first, :q1_payout], [second, :q2_payout]].each do |title, key|
    distribution = FactoryBot.create(:capital_distribution, fund: @fund, entity: @fund.entity, title:, approved: true,
                                                            income_cents: 100_000_000, cost_of_investment_cents: 0,
                                                            reinvestment_cents: 0, distribution_date: Date.new(2026, 6, 30))
    expect(distribution.capital_distribution_payments.count).to eq(@fund.capital_commitments.count)
    api_ids[key] = distribution.id
  end
  payment = CapitalDistribution.find(api_ids[:q1_payout]).capital_distribution_payments.order(:id).first
  api_ids[:q1_payment] = payment.id
  api_ids[:other_investor] = @fund.capital_commitments.where.not(investor_id: payment.investor_id).first!.investor_id
end

Given("{string} has an approved distribution for the payment move check") do |_firm_name|
  fund = Fund.find(api_ids[:beta_fund])
  distribution = FactoryBot.create(:capital_distribution, fund:, entity: fund.entity, title: "Beta Payout", approved: true,
                                                          income_cents: 100_000_000, cost_of_investment_cents: 0,
                                                          reinvestment_cents: 0, distribution_date: Date.new(2026, 6, 30))
  expect(distribution.capital_distribution_payments.count).to eq(1)
  api_ids[:beta_payout] = distribution.id
end

Given("I note the totals of every distribution for the payment move check") do
  @dcov_totals_before = dcov_distribution_totals
  @dcov_payment_before = CapitalDistributionPayment.find(api_ids[:q1_payment]).attributes.slice("investor_id", "capital_commitment_id", "folio_id")
end

Then("the payment move was refused or ignored, leaving the payment on {string}") do |title|
  expect(last_api_response.status).to be_in([200, 403, 422]), "body: #{last_api_response.body.truncate(600)}"
  payment = CapitalDistributionPayment.find(api_ids[:q1_payment])
  expect(payment.capital_distribution.title).to eq(title)
  expect(payment.capital_distribution.entity_id).to eq(@entity.id)
end

Then("the payment move was refused or ignored, leaving the payment with its investor") do
  expect(last_api_response.status).to be_in([200, 403, 422]), "body: #{last_api_response.body.truncate(600)}"
  payment = CapitalDistributionPayment.find(api_ids[:q1_payment])
  expect(payment.attributes.slice("investor_id", "capital_commitment_id", "folio_id")).to eq(@dcov_payment_before)
end

Then("the totals of every distribution are unchanged after the payment move attempt") do
  expect(dcov_distribution_totals).to eq(@dcov_totals_before)
end
