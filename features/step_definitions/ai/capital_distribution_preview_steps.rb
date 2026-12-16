# frozen_string_literal: true

# Steps for features/ai/support_assistant/capital_distribution_preview.feature (a distribution before it is made, D-G2).
# Reuses the distribution answer steps (cda_*), the folios and exchange-rate steps of the capital call answers (cca_*), and
# the scripted model. The preview reads CapitalDistribution#share_for; the comparison with the payments the job makes
# (cdp_equal_to_payments) is the D-G2 proof that the preview and the job share one rule.
# Worked examples H12, E40, E41, X6, X7 — docs/modules/ai/support_assistant_plans/distributions.md § 7

module CapitalDistributionPreviewSteps
  def cdp_result = cda_result("preview_capital_distribution")

  def cdp_investor(folio)
    row = cdp_result["investors"].find { |candidate| candidate["folio_id"] == folio }
    raise "#{folio} is not in the preview: #{cdp_result['investors'].pluck('folio_id')}" unless row

    row
  end

  def cdp_counted_tables = [CapitalDistribution, CapitalDistributionPayment, ExchangeRate, AccountEntry, Audited::Audit]
end
World(CapitalDistributionPreviewSteps)

# Arguments as JSON; the fund is Golden Angels Fund I unless "fund" names Blue Peak's ("other")
Given("the model will preview a distribution with:") do |json|
  cda_lookup("preview_capital_distribution") do
    args = JSON.parse(json)
    fund = args.delete("fund") == "other" ? @other_fund : @fund
    args.merge("fund_id" => fund.id)
  end
end

# X6 — a colleague who may see distributions in the fund but not create them
Given("Arjun Rao of Golden Angels may view but not create capital distributions") do
  @arjun = FactoryBot.create(:user, entity: @entity, first_name: "Arjun", last_name: "Rao")
  @arjun.add_role(:employee)
  AccessRight.create!(owner: @fund, entity_id: @entity.id, user_id: @arjun.id, permissions: ["read"])
end

Then("the distribution preview shares with {int} investors") do |count|
  expect(cdp_result["investors_count"]).to eq(count)
end

Then("the distribution preview gives {string} an income of {string} rupees at {string} percent") do |folio, rupees, pct|
  row = cdp_investor(folio)
  expect(row["income"]).to eq(cda_money(rupees))
  expect(BigDecimal(row["percentage"])).to eq(BigDecimal(pct))
end

Then("the distribution preview says {string}") do |text|
  expect(cdp_result["note"]).to include(text)
end

Then("the distribution preview has no missing rate") do
  expect(cdp_result).not_to have_key("missing_rates")
end

Then("the distribution preview has a missing rate saying {string}") do |text|
  expect(cdp_result["missing_rates"].join("\n")).to include(text)
end

Then("the distribution preview has {int} folio with a zero share") do |count|
  expect(cdp_result["zero_share_folios"]).to eq(count)
end

Then("the distribution preview falls back to the commitment percentage for {string}") do |investor|
  expect(cdp_result["icp_fallbacks"].pluck("investor")).to include(investor)
end

# D-G2 — every folio's income, face value and reinvestment in the preview is what its payment then holds
Then("the distribution preview equals the payments of {string}") do |title|
  payments = cda_dist(title).capital_distribution_payments.to_a
  expect(payments).not_to be_empty
  payments.each do |payment|
    row = cdp_investor(payment.folio_id)
    { "income" => payment.income_cents, "face_value_for_redemption" => payment.cost_of_investment_cents, "reinvestment" => payment.reinvestment_cents }.each do |key, cents|
      expect(row[key]).to eq(cents.to_d.round.zero? ? nil : Money.new(cents.to_d.round, "INR").format), "#{payment.folio_id} #{key}"
    end
  end
end

When("the counts of distributions, payments, exchange rates, ledger entries and audits are noted") do
  @cdp_counts = cdp_counted_tables.map(&:count)
end

Then("nothing was added to distributions, payments, exchange rates, ledger entries or audits") do
  expect(cdp_counted_tables.map(&:count)).to eq(@cdp_counts)
end

Then("previewing a distribution of {string} rupees by commitment takes at most {int} queries") do |rupees, budget|
  used = cca_count_queries { DistributionReview::Preview.new(@user, @fund, income: rupees, distribution_date: CapitalDistributionAnswerSteps::DIST_DATE.iso8601).call }
  expect(used).to be <= budget
end

# B10 review 2 — a folio whose currency was never set (the job reports it like a missing rate)
Given("the folio {string} has no folio currency") do |folio|
  cca_commitment(folio).update_columns(folio_currency: nil)
end
