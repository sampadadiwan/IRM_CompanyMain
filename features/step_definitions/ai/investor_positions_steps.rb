# frozen_string_literal: true

# Steps for features/ai/mcp_server/investor_positions.feature. Money rows are written straight to their tables: the lookup only reads them, and
# making a call through its model would generate remittances and notices.

def positions_stamp = { created_at: Time.current, updated_at: Time.current }

def positions_investor(entity, name)
  Investor.find_by(entity:, investor_name: name) || begin
    company = FactoryBot.create(:entity, entity_type: "Investor", name:)
    FactoryBot.create(:investor, entity_id: entity.id, investor_entity_id: company.id, investor_name: name, category: "LP")
  end
end

def positions_commit(fund, name, amount)
  folio = FactoryBot.create(:capital_commitment, fund:, entity: fund.entity, investor: positions_investor(fund.entity, name), unit_type: "Series A", commitment_date: Time.zone.today - 2.years)
  folio.update_columns(committed_amount_cents: amount * 100, orig_committed_amount_cents: amount * 100, folio_committed_amount_cents: amount * 100)
  folio
end

def positions_folio(fund_name, investor_name)
  CapitalCommitment.find_by!(fund: cfo_fund(fund_name), investor: Investor.find_by!(entity: @entity, investor_name:))
end

# @return [Integer] the call's id
def positions_call(fund, name, approved:, due:)
  CapitalCall.insert!({ entity_id: fund.entity_id, fund_id: fund.id, name:, approved:, call_date: due - 14, due_date: due, **positions_stamp })
  CapitalCall.find_by!(fund:, name:).id
end

def positions_remittance(folio, call_id, called:, paid:, fields: {})
  CapitalRemittance.insert!({ entity_id: folio.entity_id, fund_id: folio.fund_id, capital_call_id: call_id, capital_commitment_id: folio.id, investor_id: folio.investor_id,
                              folio_id: folio.folio_id, investor_name: folio.investor_name, call_amount_cents: called * 100, collected_amount_cents: paid * 100, verified: true,
                              remittance_date: Time.zone.today - 30, json_fields: fields, **positions_stamp })
end

Given("the positions lookup has {string} committed {int} to {string}") do |investor_name, amount, fund_name|
  positions_commit(cfo_fund(fund_name), investor_name, amount)
end

Given("the positions lookup has {string} in {string} called for {int} with {int} paid, due {int} days ago") do |investor_name, fund_name, called, paid, days|
  call_id = positions_call(cfo_fund(fund_name), "Call #{SecureRandom.hex(3)}", approved: true, due: Time.zone.today - days)
  positions_remittance(positions_folio(fund_name, investor_name), call_id, called:, paid:)
end

Given("the positions lookup has {string} in {string} on a call for {int} that is not approved") do |investor_name, fund_name, called|
  call_id = positions_call(cfo_fund(fund_name), "Draft call", approved: false, due: Time.zone.today + 30)
  positions_remittance(positions_folio(fund_name, investor_name), call_id, called:, paid: 0)
end

Given("the positions lookup has {string} in {string} given back {int} paid and {int} not paid yet") do |investor_name, fund_name, paid, waiting|
  folio = positions_folio(fund_name, investor_name)
  own = { entity_id: folio.entity_id, fund_id: folio.fund_id }
  CapitalDistribution.insert!({ **own, title: "Dist 1", approved: true, distribution_date: Time.zone.today - 60, **positions_stamp })
  distribution = CapitalDistribution.find_by!(fund_id: folio.fund_id, title: "Dist 1")
  { paid => true, waiting => false }.each do |amount, completed|
    CapitalDistributionPayment.insert!({ **own, capital_distribution_id: distribution.id, investor_id: folio.investor_id, capital_commitment_id: folio.id, folio_id: folio.folio_id, completed:,
                                                net_payable_cents: amount * 100, gross_payable_cents: amount * 100, payment_date: Time.zone.today - 60, **positions_stamp })
  end
end

Given("the positions lookup has {string} in {string} valued at {int} with carry {int} on {string}") do |investor_name, fund_name, value, carry, day|
  folio = positions_folio(fund_name, investor_name)
  { "Portfolio FMV" => value, "Estimated Carry" => carry }.each_with_index do |(name, amount), index|
    # The table's ids come from MySQL; the test database does not number them
    AccountEntry.insert!({ id: AccountEntry.maximum(:id).to_i + index + 1, entity_id: folio.entity_id, fund_id: folio.fund_id, capital_commitment_id: folio.id, investor_id: folio.investor_id,
                           folio_id: folio.folio_id, name:, entry_type: name, reporting_date: Date.parse(day), amount_cents: amount * 100, cumulative: false, **positions_stamp })
  end
end

Given("the positions lookup has {string} in {string} with the companies valued at {string} on {string}") do |investor_name, fund_name, values, day|
  folio = positions_folio(fund_name, investor_name)
  values.split(", ").each_with_index do |amount, index|
    AccountEntry.insert!({ id: AccountEntry.maximum(:id).to_i + 1, entity_id: folio.entity_id, fund_id: folio.fund_id, capital_commitment_id: folio.id, investor_id: folio.investor_id, folio_id: folio.folio_id,
                           name: "Portfolio FMV", entry_type: "Portfolio Allocation", parent_type: "AggregatePortfolioInvestment", parent_id: index + 1, reporting_date: Date.parse(day),
                           amount_cents: amount.to_i * 100, cumulative: false, **positions_stamp })
  end
end

Given("the positions lookup has {string} in {string} with {int} paid on a call that is not approved") do |investor_name, fund_name, paid|
  call_id = positions_call(cfo_fund(fund_name), "Never marked", approved: false, due: Time.zone.today - 30)
  positions_remittance(positions_folio(fund_name, investor_name), call_id, called: paid, paid:)
end

Given("the positions lookup has the commitment of {string} in {string} raised by {int} because {string}") do |investor_name, fund_name, amount, reason|
  folio = positions_folio(fund_name, investor_name)
  before = folio.committed_amount_cents
  CommitmentAdjustment.insert!({ entity_id: folio.entity_id, fund_id: folio.fund_id, capital_commitment_id: folio.id, adjustment_type: "Top Up", as_of: Time.zone.today - 90, reason:,
                                 pre_adjustment_cents: before, amount_cents: amount * 100, post_adjustment_cents: before + (amount * 100), **positions_stamp })
end

# Half of the seller's folio, as FundUnitTransferService leaves it: the seller's payment split between the two folios, the buyer's copy marked
Given("the positions lookup has half of {string} in {string} sold to {string} after {int} was paid") do |seller_name, fund_name, buyer_name, paid|
  seller = positions_folio(fund_name, seller_name)
  buyer = positions_commit(seller.fund, buyer_name, seller.committed_amount_cents.to_i / 100)
  day = Time.zone.today - 100
  own = { entity_id: seller.entity_id, fund_id: seller.fund_id }
  call_id = positions_call(seller.fund, "Call before the sale", approved: true, due: day - 100)
  positions_remittance(seller, call_id, called: paid / 2, paid: paid / 2)
  original = CapitalRemittance.find_by!(capital_call_id: call_id, capital_commitment_id: seller.id)
  positions_remittance(buyer, call_id, called: paid / 2, paid: paid / 2, fields: { "transfer_id" => "token-1", "orig_id" => original.id })
  { seller => [-10, "out"], buyer => [10, "in"] }.each do |folio, (quantity, moved)|
    FundUnit.insert!({ **own, capital_commitment_id: folio.id, investor_id: folio.investor_id, unit_type: "Series A", quantity:, transfer: moved, issue_date: day, price_cents: 5000,
                              reason: "transfer_id: token-1", **positions_stamp })
  end
  FundUnitTransfer.insert!({ **own, from_commitment_id: seller.id, to_commitment_id: buyer.id, transfer_ratio: 50, transfer_date: day, price: 50, premium: 0, transfer_account_entries: false,
                                    transfer_token: "token-1", status: "completed", **positions_stamp })
end

Given("the positions lookup has {string} in {string} holding {int} units") do |investor_name, fund_name, quantity|
  folio = positions_folio(fund_name, investor_name)
  FundUnit.insert!({ entity_id: folio.entity_id, fund_id: folio.fund_id, capital_commitment_id: folio.id, investor_id: folio.investor_id, unit_type: "Series A", quantity:,
                     issue_date: Time.zone.today - 300, price_cents: 5000, **positions_stamp })
end

Given("the positions lookup has {string} in {string} valued at {int} on the day of the sale") do |investor_name, fund_name, value|
  sale = FundUnitTransfer.find_by!(from_commitment_id: positions_folio(fund_name, investor_name).id)
  step %(the positions lookup has "#{investor_name}" in "#{fund_name}" valued at #{value} with carry 0 on "#{sale.transfer_date.iso8601}")
end

Given("the positions lookup has {string} in {string} with a real return of {int} and a published what-if of {int}") do |investor_name, fund_name, real, what_if|
  folio = positions_folio(fund_name, investor_name)
  { "Default" => [real, false], "What-if" => [what_if, true] }.each do |scenario, (value, latest)|
    FundRatio.insert!({ entity_id: folio.entity_id, fund_id: folio.fund_id, capital_commitment_id: folio.id, owner_type: "CapitalCommitment", owner_id: folio.id, name: "XIRR", value:,
                        end_date: Date.new(2024, 3, 31), scenario:, latest:, **positions_stamp })
  end
end

Given("the positions lookup has another firm with {string} committed") do |investor_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Rival FM", currency: "INR")
  positions_commit(FactoryBot.create(:fund, entity: other, name: "Rival Fund", currency: "INR"), investor_name, 900)
end

Then("the positions lookup's row for {string} should have:") do |name, table|
  row = @mcp_payload.find { |one| [one["investor"], one["buyer"]].include?(name) }
  expect(row).to be_present, "no row for #{name} in #{@mcp_payload}"
  # "nothing" is an empty column: a figure that is not known, or a thing there is none of
  table.rows_hash.each { |column, value| expect(row[column].to_s).to eq(value == "nothing" ? "" : value), "#{column}: #{row[column].inspect}" }
end

Then("the positions lookup should list exactly {string}") do |names|
  expect(@mcp_payload.reject { |row| row["row_type"] == "others" }.pluck("investor")).to eq(names.split(", "))
end

Then("the positions lookup should be offered to the fund's staff and not to its investors") do
  expect(InvestorPositionsTool.accessible_by?(@user)).to be(true)
  lp = FactoryBot.create(:user, entity: Investor.find_by!(entity: @entity, investor_name: "Vridhi Insurance").investor_entity)
  lp.update_columns(curr_role: "investor")
  expect(InvestorPositionsTool.accessible_by?(lp.reload)).to be(false)
end
