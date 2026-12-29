# frozen_string_literal: true

# Steps for the fund review (features/ai/jarvis/jarvis_review_fund.feature, rules FUND-* in docs/modules/ai/jarvis/jarvis_reviews_design.md).
# The writer is the review feature's fake chat; the pack reads the real tools as the user.
module JarvisReviewFundSteps
  def jrf_fund(name) = Fund.unscoped.find_by!(name: name)

  def jrf_firm(fund) = fund.entity

  # A holding the way the position screen would have it after its buys and sells
  def jrf_holding(fund, company, attrs)
    firm = fund.entity
    investor = Investor.find_by(entity_id: firm.id, investor_name: company) ||
               Investor.create!(entity_id: firm.id, investor_name: company, primary_email: "#{company.parameterize}@example.com", category: "Portfolio Company")
    instrument = InvestmentInstrument.create!(entity: firm, portfolio_company: investor, name: "#{company} Equity", category: "Unlisted",
                                              sub_category: "Equity", sector: "Software", currency: fund.currency)
    values = attrs.split(";").to_h { |pair| pair.split("=", 2).map(&:strip) }
    holding = AggregatePortfolioInvestment.new(entity: firm, fund: fund, portfolio_company: investor, investment_instrument: instrument,
                                               portfolio_company_name: company, quantity: values.fetch("quantity", 0),
                                               bought_quantity: values.fetch("bought_quantity", 0), sold_quantity: 0, transfer_quantity: 0)
    holding.assign_attributes(bought_amount_cents: values.fetch("bought", 0).to_d * 100, sold_amount_cents: values.fetch("sold", 0).to_d * 100,
                              fmv_cents: values.fetch("fmv", 0).to_d * 100, cost_of_remaining_cents: values.fetch("cost", 0).to_d * 100,
                              unrealized_gain_cents: values.fetch("unrealized", 0).to_d * 100, gain_cents: 0, transfer_amount_cents: 0, portfolio_income_cents: 0)
    holding.save!
  end

  def jrf_ratio(fund, name, value, date, latest:)
    shown = if value.nil?
              "Not defined"
            else
              (name == "XIRR" ? "#{format('%.2f', value)}%" : "#{format('%.2f', value)}x")
            end
    FundRatio.create!(entity_id: fund.entity_id, fund: fund, owner: fund, name: name, value: value, display_value: shown, end_date: Date.parse(date),
                      latest: latest, scenario: "Default")
  end

  def jrf_flags = jr_review["flags"]
end

World(JarvisReviewFundSteps)

Given("{string} has the fund {string} with {int} committed, {int} called, {int} collected and {int} distributed") do |firm, name, committed, called, collected, distributed|
  fund = jarvis_fund(name, firm)
  fund.update_columns(committed_amount_cents: committed * 100, call_amount_cents: called * 100, collected_amount_cents: collected * 100,
                      distribution_amount_cents: distributed * 100, currency: "INR")
end

Given("the fund {string} has the ratio {string} of {string} on {string} and {string} on {string}") do |fund, name, now, now_date, before, before_date|
  jrf_ratio(jrf_fund(fund), name, now.to_d, now_date, latest: true)
  jrf_ratio(jrf_fund(fund), name, before.to_d, before_date, latest: false)
end

Given("the fund {string} has the ratio {string} of {string} on {string} and nothing earlier") do |fund, name, now, now_date|
  jrf_ratio(jrf_fund(fund), name, now.to_d, now_date, latest: true)
end

Given("the fund {string} has the ratio {string} with no defined value on {string}") do |fund, name, date|
  jrf_ratio(jrf_fund(fund), name, nil, date, latest: true)
end

Given("the fund {string} has the position {string} with {string}") { |fund, company, attrs| jrf_holding(jrf_fund(fund), company, attrs) }

Given("the call {string} of {string} is not approved") { |call, _fund| CapitalCall.find_by!(name: call).update_columns(approved: false) }

Given("the fund {string} has an open call {string} due in {int} days") do |fund, name, days|
  call = jarvis_call(jrf_fund(fund), name)
  call.update_columns(due_date: days.days.from_now.to_date, call_date: 5.days.ago.to_date, approved: true, call_amount_cents: 100_000_00)
end

Given("the fund {string} is a feeder of the master fund {string}") do |feeder, master|
  jrf_fund(feeder).update_columns(master_fund_id: jrf_fund(master).id)
end

Given("the fund {string} is a snapshot taken on {string}") do |name, date|
  jrf_fund(name).update_columns(snapshot: true, snapshot_date: Date.parse(date))
end

When("Meera asks Jarvis to review the fund {string}") do |name|
  jv_tool("start_review", { kind: "fund", id: jrf_fund(name).id })
  @jr_told = @jarvis_json["for_model"]
end

Then("the fund review has no {string} flag in the section {string}") do |severity, section|
  flags = jrf_flags.select { |f| f["section"] == section }
  expect(flags.pluck("severity")).not_to include(severity), flags.map { |f| "#{f['severity']}: #{f['text']}" }.inspect
end

Then("the fund review has no {string} flag") do |severity|
  expect(jrf_flags.pluck("severity")).not_to include(severity), jrf_flags.map { |f| "#{f['severity']}: #{f['text']}" }.inspect
end

Then("the review has no flag in the section {string}") do |title|
  expect(jrf_flags.pluck("section")).not_to include(title), jrf_flags.map { |f| "#{f['section']}: #{f['text']}" }.inspect
end

Then("the review has the fact {string} with the displayed value {string}") do |label, shown|
  fact = jr_review["facts"].find { |f| f["label"] == label }
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect(JarvisReviewPack.display(fact.symbolize_keys)).to eq(shown)
end

# The list tools cap at 500 rows; a small cap makes "N of M" visible with a handful of positions
Given("the fund review reads at most {int} positions") { |count| stub_const("JarvisReviewPack::Fund::LIST_LIMIT", count) }

When("Meera asks Jarvis to review the fund {string} of another firm") do |name|
  jv_tool("start_review", { kind: "fund", id: Fund.find_by!(name: name).id })
  @jr_told = @jarvis_json["for_model"]
end

Then("the review has no fact labelled {string}") do |label|
  expect(jr_review["facts"].pluck("label")).not_to include(label)
end

# The fund's called figure comes from the remittances of APPROVED calls: an approved call (not yet due) and a draft one
def jrf_call(fund, name, amount, approved:)
  call = jarvis_call(fund, name)
  call.update_columns(due_date: 20.days.from_now.to_date, call_date: 5.days.ago.to_date, approved: approved, call_basis: "Percentage of Commitment")
  jarvis_remittance(fund, call, "#{name} Investor", amount)
  call
end

Given("the fund {string} has an approved call {string} of {int} not yet due") { |fund, name, amount| jrf_call(jrf_fund(fund), name, amount, approved: true) }

Given("the fund {string} has a draft call {string} of {int} not yet due") { |fund, name, amount| jrf_call(jrf_fund(fund), name, amount, approved: false) }

def jrf_payment(fund, distribution, label, amount, completed:, date:)
  firm = fund.entity
  investor = FactoryBot.create(:investor, entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{label} Family"), investor_name: label)
  commitment = FactoryBot.create(:capital_commitment, fund: fund, entity: firm, investor: investor, folio_id: "D-#{label.parameterize}")
  payment = FactoryBot.build(:capital_distribution_payment, fund: fund, entity: firm, capital_distribution: distribution, investor: investor,
                                                            capital_commitment: commitment, folio_id: commitment.folio_id)
  payment.save!(validate: false)
  payment.update_columns(net_payable_cents: amount * 100, gross_payable_cents: amount * 100, completed: completed, payment_date: date)
  # the fund's gross counter is kept by callbacks the validate-less save skips
  fund.update_columns(distribution_amount_cents: CapitalDistributionPayment.where(fund_id: fund.id).sum(:gross_payable_cents))
end

Given("the fund {string} has an approved distribution {string} with a paid payment of {int} and an unpaid payment of {int} due {int} days ago") do |fund, title, paid, unpaid, days|
  fund = jrf_fund(fund)
  distribution = FactoryBot.build(:capital_distribution, fund: fund, entity: fund.entity, title: title)
  distribution.save!(validate: false)
  distribution.update_columns(approved: true, distribution_date: (days + 10).days.ago.to_date)
  jrf_payment(fund, distribution, "Paid Investor", paid, completed: true, date: (days + 5).days.ago.to_date)
  jrf_payment(fund, distribution, "Unpaid Investor", unpaid, completed: false, date: days.days.ago.to_date)
end

Given("the fund {string} has an upcoming distribution {string} in {int} days") do |fund, title, days|
  fund = jrf_fund(fund)
  distribution = FactoryBot.build(:capital_distribution, fund: fund, entity: fund.entity, title: title)
  distribution.save!(validate: false)
  distribution.update_columns(approved: true, distribution_date: days.days.from_now.to_date)
end

# An overdue duty two months back: the deadline read is real, with one overdue duty added to its answer; the query it was asked is kept
Given("the fund {string} has an overdue duty {string} {int} days ago") do |_fund, title, days|
  @jrf_deadline_args = nil
  test = self
  allow_any_instance_of(JarvisReviewPack::Fund).to receive(:read).and_wrap_original do |original, name, **args|
    result = original.call(name, **args)
    next result unless name == "list_fund_deadlines" && result.is_a?(Array)

    test.instance_variable_set(:@jrf_deadline_args, args)
    result + [{ "kind" => "compliance_duty", "title" => title, "date" => days.days.ago.to_date.iso8601, "state" => "overdue" }]
  end
end

Then("the deadlines were read from at least {int} days back and without capital calls") do |days|
  query = @jrf_deadline_args[:query]
  expect(Date.iso8601(query[:date_gteq])).to be <= days.days.ago.to_date
  expect(query[:kind_not_eq]).to eq("capital_call")
end
