# frozen_string_literal: true

# Steps for the Jarvis distribution review (features/ai/jarvis/jarvis_review_distribution.feature). Gemini is the same fake writer as the
# capital call review's (jarvis_review_steps.rb). Payments are written the way the distribution's job would have left them: the
# distribution's gross and net are the payments' sums unless a scenario says otherwise.
module JarvisReviewDistributionSteps
  def jrd_dist(title = "Distribution 3") = CapitalDistribution.find_by!(title: title)

  # One investor's payment of a distribution, with a commitment (folio) that existed before the distribution was made
  def jrd_payment(fund, dist, row)
    firm = fund.entity
    investor = FactoryBot.create(:investor, entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{row['investor']} Family"),
                                            investor_name: row["investor"])
    commitment = jrd_commitment(fund, investor, row["investor"])
    payment = FactoryBot.build(:capital_distribution_payment, fund:, entity: firm, capital_distribution: dist, investor:, capital_commitment: commitment,
                                                              folio_id: commitment.folio_id, investor_name: row["investor"])
    payment.save!(validate: false)
    payment.update_columns(gross_payable_cents: row["gross"].to_i * 100, income_cents: row["gross"].to_i * 100, cost_of_investment_cents: 0, net_payable_cents: row["net"].to_i * 100, percentage: row["percentage"].to_d,
                           completed: jr_yes?(row["completed"]), notification_sent: jr_yes?(row["notice sent"]))
    payment
  end

  def jrd_commitment(fund, investor, name)
    commitment = FactoryBot.create(:capital_commitment, fund:, entity: fund.entity, investor:, folio_id: "F-#{name.parameterize}")
    commitment.update_columns(created_at: 3.days.ago, investor_name: name)
    commitment
  end
end

World(JarvisReviewDistributionSteps)

Given("{string} has the distribution {string} of {string} dated {int} days ago, {word}, with these payments:") do |firm, title, fund_name, days, approval, table|
  fund = jarvis_fund(fund_name, firm)
  dist = FactoryBot.build(:capital_distribution, fund:, entity: fund.entity, title:)
  dist.save!(validate: false)
  dist.capital_distribution_payments.destroy_all
  dist.update_columns(distribution_date: days.days.ago.to_date, approved: approval == "approved", created_at: 1.day.ago, distribution_on: 0,
                      generate_payments: true, carry_cents: 0, fee_cents: 0, send_notification_on_complete: true, manual_generation: false)
  rows = table.hashes.map { |row| jrd_payment(fund, dist, row) }
  dist.update_columns(gross_amount_cents: rows.sum(&:gross_payable_cents), distribution_amount_cents: rows.sum(&:net_payable_cents),
                      completed_distribution_amount_cents: rows.select(&:completed).sum(&:net_payable_cents), cost_of_investment_cents: 0)
  @jr_firm = firm
end

Given("the fund {string} has a commitment of {string} that has no payment in {string}") do |fund_name, investor_name, _title|
  fund = jarvis_fund(fund_name)
  investor = FactoryBot.create(:investor, entity: fund.entity, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{investor_name} Family"),
                                          investor_name: investor_name)
  jrd_commitment(fund, investor, investor_name)
end

Given("the distribution {string} states a gross of {int}") do |title, amount|
  jrd_dist(title).update_columns(gross_amount_cents: amount * 100)
end

Given("the distribution {string} carries {int} of carry and {int} of fee") do |title, carry, fee|
  jrd_dist(title).update_columns(carry_cents: carry * 100, fee_cents: fee * 100)
end

Given("the distribution {string} is an imported record") { |title| jrd_dist(title).update_columns(manual_generation: true) }

Given("the distribution {string} does not send notices on completion") { |title| jrd_dist(title).update_columns(send_notification_on_complete: false) }

Given("the distribution {string} is an upload that pays only some investors") { |title| jrd_dist(title).update_columns(distribution_on: 2, generate_payments: false) }

Given("the distribution {string} has an Income of {int} edited after its payments were made") { |title, amount| jrd_dist(title).update_columns(income_cents: amount * 100) }

Given("the notice of the payment of {string} in {string} has not been sent") do |investor, title|
  jrd_dist(title).capital_distribution_payments.find_by!(investor_name: investor).update_columns(notification_sent: false)
end

When("Meera asks Jarvis to review the capital distribution {string}") do |title|
  jv_tool("start_review", { kind: "capital_distribution", id: jrd_dist(title).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the capital distribution {string} of another firm") do |title|
  jv_tool("start_review", { kind: "capital_distribution", id: CapitalDistribution.find_by!(title: title).id })
  @jr_told = @jarvis_json["for_model"]
end

Given("the distribution review reads at most {int} payments") { |count| stub_const("JarvisReviewPack::CapitalDistribution::LIST_LIMIT", count) }
