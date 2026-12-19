# frozen_string_literal: true

# Steps for the LP (investor) review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.8, rules LP-*). Gemini is mocked by the review steps'
# fake writer (jarvis_review_steps.rb); everything else (the tool-call endpoint, the pack, the tools, the run job, the checks) is real.
module JarvisReviewInvestorSteps
  def jri_investor(name = "Arora Holdings") = Investor.find_by!(investor_name: name)

  # One folio of the investor in a fund, written the way the app leaves it (callbacks skipped; the columns the pack reads are set)
  def jri_commitment(investor, fund, folio, committed:, called: 0, **columns)
    commitment = FactoryBot.build(:capital_commitment, fund:, entity: fund.entity, investor:, folio_id: folio, folio_currency: fund.currency)
    commitment.save!(validate: false)
    commitment.update_columns({ committed_amount_cents: committed * 100, call_amount_cents: called * 100, investor_name: investor.investor_name,
                                onboarding_completed: true }.merge(columns))
    commitment
  end

  def jri_remittance(call, commitment, called:, collected: 0, verified: false, notified: true, payment_date: nil)
    remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund: call.fund, entity: call.entity, investor: commitment.investor,
                                                       capital_commitment: commitment, folio_id: commitment.folio_id)
    remittance.save!(validate: false)
    remittance.update_columns(call_amount_cents: called * 100, collected_amount_cents: collected * 100, verified:, notification_sent: notified,
                              payment_date:, status: collected >= called ? "Paid" : "Pending")
    remittance
  end

  def jri_call(fund, name, due_in_days, approved: true)
    call = jarvis_call(fund, name)
    call.update_columns(due_date: Time.zone.today + due_in_days, call_date: Time.zone.today + due_in_days - 30, approved:)
    call
  end

  def jri_kyc(investor, name, expiry_in_days, verified)
    kyc = FactoryBot.build(:investor_kyc, entity: investor.entity, investor:, full_name: name)
    kyc.save!(validate: false)
    kyc.update_columns(expiry_date: Time.zone.today + expiry_in_days, verified:)
    kyc
  end

  def jri_payment(fund, commitment, net:, completed:, payment_in_days:, notified: true, approved: true)
    distribution = FactoryBot.build(:capital_distribution, fund:, entity: fund.entity, title: "Dist #{commitment.folio_id} #{net}")
    distribution.save!(validate: false)
    distribution.update_columns(approved:)
    # Saving a distribution generates a payment for every folio of the fund; this scenario wants exactly the one payment it names
    CapitalDistributionPayment.where(capital_distribution_id: distribution.id).delete_all
    payment = FactoryBot.build(:capital_distribution_payment, fund:, entity: fund.entity, capital_distribution: distribution, investor: commitment.investor)
    payment.capital_commitment = commitment
    payment.save!(validate: false)
    payment.update_columns(net_payable_cents: net * 100, completed:, notification_sent: notified, payment_date: Time.zone.today + payment_in_days,
                           investor_name: commitment.investor.investor_name, folio_id: commitment.folio_id)
    payment
  end

  def jri_review_ids(fragment) = jr_review["flags"].find { |f| f["text"].include?(fragment) }&.fetch("fact_ids")

  def jri_fact(label) = jr_review["facts"].find { |f| f["label"] == label }
end

World(JarvisReviewInvestorSteps)

# The investor's whole history in two funds: INR "Fund II" and a USD "Fund III" whose folio is held in INR
#   Fund II   Call 3 due 90 days ago, paid in full 10 days late; Call 4 due 40 days ago, nothing paid, notice not sent; Call 5 due 10 days ago, nothing paid
#   Fund III  Call 1 due in 5 days, nothing paid, notice not sent
Given("{string} has the investor {string} with folios in {string} and {string} and these gaps:") do |firm, name, fund_two, fund_three, _table|
  entity = jarvis_firm(firm)
  inr = jarvis_fund(fund_two, firm)
  usd = jarvis_fund(fund_three, firm)
  inr.update_columns(currency: "INR")
  usd.update_columns(currency: "USD")
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family")
  investor = FactoryBot.create(:investor, entity:, investor_entity:, investor_name: name)
  expired = jri_kyc(investor, "#{name} Pvt Ltd", -20, true)
  trust = jri_kyc(investor, "#{name} Trust", 30, false)
  jri_kyc(investor, "#{name} Old Pvt Ltd", -400, true) # replaced: linked to no folio, so never flagged
  inr_folio = jri_commitment(investor, inr, "A-1", committed: 10_000_000, called: 8_500_000, onboarding_completed: false, investor_kyc_id: expired.id,
                                                   collected_amount_cents: 1_000_000 * 100)
  usd_folio = jri_commitment(investor, usd, "B-1", committed: 2_000_000, called: 500_000, folio_currency: "INR", folio_committed_amount_cents: 160_000_000 * 100)
  jri_commitment(investor, inr, "A-2", committed: 0, investor_kyc_id: trust.id)
  jri_remittance(jri_call(inr, "Call 3", -90), inr_folio, called: 1_000_000, collected: 1_000_000, verified: true, payment_date: Time.zone.today - 80)
  jri_remittance(jri_call(inr, "Call 4", -40), inr_folio, called: 4_500_000)
  jri_remittance(jri_call(inr, "Call 5", -10), inr_folio, called: 3_000_000)
  jri_remittance(jri_call(inr, "Call 6", -5), inr_folio, called: 100_000, notified: false)
  jri_remittance(jri_call(inr, "Call 7", -5, approved: false), inr_folio, called: 200_000)
  jri_remittance(jri_call(usd, "Call 1", 5), usd_folio, called: 500_000, notified: false)
  jri_payment(inr, inr_folio, net: 800_000, completed: true, payment_in_days: -60)
  jri_payment(inr, inr_folio, net: 250_000, completed: false, payment_in_days: -15, notified: false)
  jri_payment(inr, inr_folio, net: 50_000, completed: false, payment_in_days: -3, approved: false)
  @jr_firm = firm
end

# A tidy investor: one folio, paid on time, a valid verified KYC, onboarded, nothing pending
Given("{string} has the investor {string} with one paid-up folio in {string}") do |firm, name, fund_name|
  entity = jarvis_firm(firm)
  fund = jarvis_fund(fund_name, firm)
  fund.update_columns(currency: "INR")
  investor = FactoryBot.create(:investor, entity:, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"), investor_name: name)
  kyc = jri_kyc(investor, "#{name} Pvt Ltd", 400, true)
  folio = jri_commitment(investor, fund, "T-1", committed: 5_000_000, called: 1_000_000, investor_kyc_id: kyc.id, collected_amount_cents: 1_000_000 * 100)
  jri_remittance(jri_call(fund, "Call 7", -20), folio, called: 1_000_000, collected: 1_000_000, verified: true, payment_date: Time.zone.today - 25)
  jri_payment(fund, folio, net: 100_000, completed: true, payment_in_days: -5)
end

Given("the investor {string} has no commitments") do |name|
  FactoryBot.create(:investor, entity: jarvis_firm("Demo Capital"), investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"),
                               investor_name: name)
end

When("Meera asks Jarvis to review the investor {string}") do |name|
  jv_tool("start_review", { kind: "investor", id: jri_investor(name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the investor {string} of another firm") do |name|
  jv_tool("start_review", { kind: "investor", id: jri_investor(name).id })
  @jr_told = @jarvis_json["for_model"]
end

Given("the investor {string} belongs to another firm {string}") do |name, firm|
  other = jarvis_firm(firm)
  FactoryBot.create(:investor, entity: other, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"), investor_name: name)
end

# Makes the reading of the remittances fail once, as a tool outage would
Given("the investor review cannot read the remittances") do
  allow_any_instance_of(JarvisReviewPack::Investor).to receive(:read).and_wrap_original do |original, name, **args|
    name == "list_capital_remittances" ? nil : original.call(name, **args)
  end
end

Given("the investor review reads at most {int} remittances") { |count| stub_const("JarvisReviewPack::Investor::LIST_LIMIT", count) }

Then("the investor review has a fact {string} of {float} {string}") do |label, value, currency|
  fact = jri_fact(label)
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect([fact["value"].to_f, fact["currency"]]).to eq([value, currency])
end

Then("the investor review has no fact {string}") { |label| expect(jri_fact(label)).to be_nil }

Then("the investor review has no fact that adds {string} and {string}") do |first, second|
  labels = jr_review["facts"].pluck("label")
  expect(labels.grep(/#{Regexp.escape(first)}.*#{Regexp.escape(second)}|#{Regexp.escape(second)}.*#{Regexp.escape(first)}/)).to be_empty
end

Then("the review has no secret KYC detail") do
  text = jr_review.to_json
  expect(text).not_to match(/PAN|ifsc|bank_account/i)
end

When("Meera asks Jarvis to review the investor with the id {int}") do |id|
  jv_tool("start_review", { kind: "investor", id: id })
  @jr_told = @jarvis_json["for_model"]
end
