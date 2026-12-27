# frozen_string_literal: true

# Steps for jarvis_deal_plans.feature and jarvis_loan_plans.feature, on top of jarvis_call_plan_steps.rb. Deals run in the outbox world's
# Demo Capital; loans in the debt features' Alpha Capital (funds/loan_steps.rb), whose Meera is handed to the plan steps.
module JarvisDealLoanPlanWorld
  def jdl_deal = Deal.find_by!(name: @jdl_deal)

  def jdl_entry(investor) = jdl_deal.deal_investors.joins(:investor).find_by!(investors: { investor_name: investor })

  def jdl_step(title) = DealActivity.templates(jdl_deal).find_by!(title:)

  def jdl_loan(borrower) = Loan.find_by!(borrower_name: borrower)

  # The actions the voice model is told of
  def jdl_offered = JarvisPlanTools.declaration("suggest_plan", User.find(@user.id)).dig(:parameters, :properties, :steps, :items, :properties, :action, :enum)
end
World(JarvisDealLoanPlanWorld)

# ---------- Deals ----------

Given("Demo Capital uses deals") do
  [outbox_firm, User.find(@outbox_meera.id)].each do |record|
    record.permissions.set(:enable_deals)
    record.save!(validate: false)
  end
end

Given("the deal {string} with the investor {string}") do |name, investor|
  @jdl_deal = name
  deal = FactoryBot.build(:deal, entity: outbox_firm, name:, currency: "INR", start_date: Time.zone.today)
  expect(CreateDeal.call(deal:, current_user: User.find(@outbox_meera.id))).to be_success
  entry = DealInvestor.new(deal:, entity: outbox_firm, investor: outbox_investor(investor), status: "Active", primary_amount_cents: 1, pre_money_valuation_cents: 0, secondary_investment_cents: 0, fee_cents: 0)
  expect(DealInvestorCreate.call(deal_investor: entry)).to be_success
end

Given("the deal step {string} gives the tasks {string}") { |title, tasks| jdl_step(title).update!(tasks_csv: tasks) }

Given("the deal step {string} emails the investor") { |title| jdl_step(title).update!(notify_investor: true) }

Given("the deal step {string} needs a document from {string}") do |title, investor|
  jdl_entry(investor).deal_activities.find_by!(title:).update!(docs_required_for_completion: true)
end

Then("the deal {string} is for {int}, with {string} at its first step") do |name, rupees, investor|
  @jdl_deal = name
  eventually do
    expect(jdl_deal.amount_cents).to eq(rupees * 100)
    expect(jdl_entry(investor)).to have_attributes(deal_activity: DealActivity.templates(jdl_deal).first, status: "Active")
  end
end

Given("deals at Demo Capital must have a {string}") do |label|
  form = FormType.create!(entity: outbox_firm, name: "Deal")
  form.form_custom_fields.create!(name: label.parameterize(separator: "_"), label:, field_type: "TextField", required: true)
end

Then("{string} is at the deal step {string}") { |investor, title| eventually { expect(jdl_entry(investor).deal_activity.title).to eq(title) } }

Then("the deal step {string} of {string} is done") { |title, investor| eventually { expect(jdl_entry(investor).deal_activities.find_by!(title:)).to be_Complete } }

Then("the deal step {string} of {string} is not done") { |title, investor| expect(jdl_entry(investor).deal_activities.find_by!(title:)).to be_Incomplete }

# ---------- Loans ----------

When("Meera closes the plan popup") do
  within("#jarvis_plan_popup_footer") { click_button("Close") }
  expect(page).to have_no_css("#jarvis_plan_modal")
end

When("Meera opens the split on the plan") { find("#{jp_card} details summary", text: "See the split").click }

When("Meera opens what step {int} of the plan saved") do |number|
  @jdl_window = window_opened_by { find("[data-jarvis-plan-step='#{number}']").click_link("Open") }
end

Then("the page of the loan of {string} is shown") do |borrower|
  within_window(@jdl_window) { expect(page).to have_current_path(loan_path(jdl_loan(borrower)), ignore_query: true) }
end

Given("Meera uses Jarvis at Alpha Capital") do
  @outbox_meera = @meera
  @outbox_users = { "Meera" => @meera }
  jarvis_enable!("Alpha Capital")
  @user = User.find(@meera.id)
  @jarvis_users = { "Meera" => @user }
  @entity = @user.entity
  log_in(@user)
end

Given("the loan of {string} has terms still being written, for {int}") do |borrower, rupees|
  loan = ln_make_loan(borrower, "15% NCD", amount: rupees, from: "2027-03-31", to: "2030-03-31", interest: ln_fixed(15), stage: "submitted")
  ln_ok(ln_request { LoanTermsAction.withdraw(loan.latest_version, user: @meera) })
end

When("a colleague records {int} received from {string} on {string}") do |rupees, borrower, date|
  ln_ok(LoanReceiptPoster.call(jdl_loan(borrower), { received_on: Date.parse(date), cash_cents: rupees * 100, tax_cents: 0, client_token: SecureRandom.uuid }, user: @rahul))
end

Then("the loan of {string} has received {int}, {int} of it interest") do |borrower, rupees, interest|
  eventually do
    receipts = jdl_loan(borrower).loan_receipts.live
    expect([receipts.sum(:cash_cents), LoanReceiptMatch.where(loan_receipt: receipts).sum(:interest_cents)]).to eq([rupees * 100, interest * 100])
  end
end

Then("the loan of {string} has lent {int}") { |borrower, rupees| eventually { expect(jdl_loan(borrower).drawn_cents).to eq(rupees * 100) } }

Then("the terms of the loan of {string} are {string}") { |borrower, status| eventually { expect(jdl_loan(borrower).latest_version.status).to eq(status) } }

Then("the loan of {string} is on {string}") { |borrower, status| eventually { expect(jdl_loan(borrower).credit_status).to eq(status) } }

Then("the loan of {string} has the charge {string} of {int}") do |borrower, type, rupees|
  eventually { expect(jdl_loan(borrower).loan_dues.live.where(kind: "charge").pluck(:charge_type, :fee_cents)).to eq([[type, rupees * 100]]) }
end

Then("the covenant {string} of the loan of {string} has the result {string}") do |name, borrower, result|
  eventually { expect(jdl_loan(borrower).loan_covenants.find_by!(name:).loan_covenant_tests.where(current: true).pluck(:result)).to eq([result]) }
end

Then("the fund has borrowed {int} from {string}") do |rupees, lender|
  eventually { expect(FundFacility.find_by!(lender_name: lender).drawn_cents).to eq(rupees * 100) }
end

# The values say where to find an id. A lookup that was renamed or put behind another would leave Jarvis asking for one it does not have
Then("every lookup the actions name is one Jarvis has") do
  user = User.find(@user.id)
  named = JarvisActionCatalogue.words(user).scan(/\b(?:list|get)_[a-z_]+\b/).uniq
  expect(named).not_to be_empty
  expect(named - JarvisToolAllowlist.tools_for(user:, entity: user.entity).keys).to eq([])
end

Then("Jarvis is offered {string}") { |action| expect(jdl_offered).to include(action) }
Then("Jarvis is not offered {string}") { |action| expect(jdl_offered).not_to include(action) }
