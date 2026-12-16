# frozen_string_literal: true

# Steps for features/ai/support_assistant/support_assistant_b10.feature (batch B10 of the real-model check:
# docs/modules/ai/support_assistant_real_model_check.md "Issues found"). Reuses the fund performance (fpa_*) and
# distribution (cda_*) helpers and the scripted model; nothing here writes anything the product does not.

# B10-1 — a portfolio company's stored IRR (owner Investor) and one of its holdings' (owner AggregatePortfolioInvestment)
Given("Golden Angels Fund I has a company IRR of {string} and a holding IRR of {string} on {string}") do |company_shown, holding_shown, date|
  api = @fund.aggregate_portfolio_investments.order(:id).first
  raise "the fund has no holding" unless api

  on = Date.parse(date)
  @b10_company_ratio = FundRatio.create!(entity_id: @entity.id, fund: @fund, owner: api.portfolio_company, name: "IRR", value: company_shown.to_d,
                                         display_value: "#{company_shown} %", end_date: on, scenario: "Default")
  @b10_holding_ratio = FundRatio.create!(entity_id: @entity.id, fund: @fund, owner: api, name: "IRR", value: holding_shown.to_d,
                                         display_value: "#{holding_shown} %", end_date: on, scenario: "Default")
end

Given("the model will call {string} for the {word} IRR row") do |tool, level|
  ratio = level == "company" ? @b10_company_ratio : @b10_holding_ratio
  args = tool == "list_ratio_inputs" ? { "input" => "cash_flows" } : {}
  @scripted_llm.calls << [tool, -> { { "fund_ratio_id" => ratio.id }.merge(args) }]
end

# B10-4 — the order the preview lists folios in
Then("the distribution preview lists the folios in the order {string}") do |folios|
  expect(cdp_result["investors"].pluck("folio_id")).to eq(folios.split(",").map(&:strip))
  expect(cdp_result["investors_order"]).to include("largest")
end

# B10-5 — payments of one distribution, by the capital_distribution_ids argument
Given("the model will list the payments of {string} with:") do |title, json|
  extra = JSON.parse(json)
  cda_lookup("list_capital_distribution_payments") do
    # capital_distribution_ids alone satisfies the at-least-one-filter guard (no fund_ids)
    extra.merge("capital_distribution_ids" => [cda_dist(title).id])
  end
end

Then("the payment list holds {int} payments, all of {string}") do |count, title|
  rows = cda_result("list_capital_distribution_payments")
  expect(rows.size).to eq(count)
  expect(rows.pluck("capital_distribution_id").uniq).to eq([cda_dist(title).id])
end

Then("the payment list holds only completed payments") do
  expect(cda_result("list_capital_distribution_payments").pluck("completed").uniq).to eq([true])
end

# B10-6 — nothing the model reads is an empty value
Then("the explanation of the payment has no empty value") do
  empty = cda_explanation.select { |_, value| value.nil? || value.to_s.strip.empty? }
  expect(empty).to be_empty
end

# B10 review 3 — the holding row is a scenario's projection, not the recorded figure
Given("the holding IRR row belongs to the scenario {string}") do |name|
  @b10_holding_ratio.update_columns(scenario: name)
end
