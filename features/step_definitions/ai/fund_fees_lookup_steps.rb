# frozen_string_literal: true

# Steps for features/ai/mcp_server/fund_fees_lookup.feature. Rules, entries and side letters are inserted straight into their tables: making them
# through the app would run the allocation engine and read documents, and the lookup only reads what is stored.

def fees_stamp = { created_at: Time.current, updated_at: Time.current }

def fees_folio(fund_name, investor_name)
  CapitalCommitment.find_by!(fund: cfo_fund(fund_name), investor: Investor.find_by!(entity: @entity, investor_name:))
end

# @return [Integer] the entry's id. The table's ids come from MySQL; the test database does not number them
def fees_entry(fund, name, type, day, rupees, folio: nil, **more)
  id = AccountEntry.maximum(:id).to_i + 1
  AccountEntry.insert!({ id:, entity_id: fund.entity_id, fund_id: fund.id, capital_commitment_id: folio&.id, investor_id: folio&.investor_id, folio_id: folio&.folio_id, name:,
                         entry_type: type, reporting_date: Date.parse(day), amount_cents: rupees * 100, cumulative: false, generated: folio.present?, **more, **fees_stamp })
  id
end

Given("the fees lookup's {string} charges class {string} {int} percent a year on the commitment, a quarter at a time") do |fund_name, unit_class, percent|
  own = { entity_id: @entity.id, fund_id: cfo_fund(fund_name).id, **fees_stamp }
  FundUnitSetting.insert!({ **own, name: unit_class, management_fee: percent, carry: 20 })
  FundFormula.insert!({ **own, name: "Management Fee", sequence: 1, enabled: true, rule_type: "GenerateAccountEntry", entry_type: "Expense",
                               formula: "committed_amount_cents * (fund_unit_setting.management_fee / 4) / 100" })
end

Given("the fees lookup has {string} in {string} with {int} committed on {string}") do |investor_name, fund_name, rupees, day|
  investor = Investor.create!(entity_id: @entity.id, investor_name:, primary_email: "#{investor_name.parameterize}@example.com", category: "LP")
  folio = FactoryBot.create(:capital_commitment, fund: cfo_fund(fund_name), entity: @entity, investor:, unit_type: "Series A")
  folio.update_columns(committed_amount_cents: rupees * 100, orig_committed_amount_cents: rupees * 100, folio_committed_amount_cents: rupees * 100, commitment_date: day, investor_name:)
end

Given("the fees lookup has charged {string} of {string} a fee of {int} and tax of {int} for the quarter to {string}") do |investor_name, fund_name, fee, tax, day|
  folio = fees_folio(fund_name, investor_name)
  fees_entry(folio.fund, "Management Fee", "Expense", day, fee, folio:)
  fees_entry(folio.fund, "GST on Management Fee", "Expense", day, tax, folio:)
end

# A fund with one investor and none of the background's rules, so its entries' names are all there is to go by
Given("the fees lookup's {string} is a new fund of {string} with these entries:") do |fund_name, investor_name, table|
  step %(the firm has the fund "#{fund_name}" in INR)
  step %(the fees lookup has "#{investor_name}" in "#{fund_name}" with 50000000 committed on "2024-01-10")
  folio = fees_folio(fund_name, investor_name)
  table.hashes.each do |row|
    row["days"].split(", ").each { |day| fees_entry(folio.fund, row["name"], row["type"], day, row["amount"].to_i, folio:, rule_for: row["rule_for"]) }
  end
end

Given("the fees lookup's {string} keeps running totals of {int} beside its fees on {string}") do |fund_name, rupees, day|
  fund = cfo_fund(fund_name)
  # The fund's own total, a folio's running total, and a balance a rule stored as an ordinary entry
  fees_entry(fund, "Management Fee", "Expense", day, rupees, cumulative: true, generated: true)
  fees_entry(fund, "Management Fee", "Expense", day, rupees, folio: fees_folio(fund_name, "Bharat LP"), cumulative: true)
  fees_entry(fund, "Management Fee and GST to Date", "Running Total", day, rupees, folio: fees_folio(fund_name, "Bharat LP"))
end

# @return [Integer] the run's id
def fees_run(fund, from, to, tags)
  AllocationRun.insert!({ entity_id: fund.entity_id, fund_id: fund.id, user_id: @user.id, start_date: from, end_date: to, tag_list: tags.presence, run_allocations: true, status: "Success", locked: false, **fees_stamp })
  AllocationRun.where(fund_id: fund.id).maximum(:id)
end

Given("the fees lookup's {string} has a run of {string} to {string} tagged {string}") do |fund_name, from, to, tags|
  fees_run(cfo_fund(fund_name), from, to, tags)
end

Given("the fees lookup's {string} has the fees to {string} from a run of {string} to {string} tagged {string}") do |fund_name, day, from, to, tags|
  fund = cfo_fund(fund_name)
  AccountEntry.where(fund_id: fund.id, reporting_date: day).update_all(allocation_run_id: fees_run(fund, from, to, tags))
end

Given("the fees lookup has a side letter for {string} of {string} saying {string}") do |investor_name, fund_name, title|
  @entity.support_agents.set(:side_letter_obligation_agent)
  @entity.save!(validate: false)
  folio = fees_folio(fund_name, investor_name)
  document = FactoryBot.create(:document, entity: @entity, owner: folio, name: "Side Letter", user: @user, folder: folio.document_folder || Folder.first)
  side_letter = FactoryBot.create(:side_letter, capital_commitment: folio, entity: @entity, document:)
  FactoryBot.create(:side_letter_obligation, side_letter:, entity: @entity, title:).update_columns(obligation_type: "fees", review_status: "pending_review", mfn_relevant: false)
end

Given("the fees lookup has a bill {string} of {int} on {string} in {string} shared with {string}") do |name, rupees, day, fund_name, investor_name|
  fund = cfo_fund(fund_name)
  bill = fees_entry(fund, name, "Fund Expense", day, rupees)
  fees_entry(fund, name, "Expense", day, rupees, folio: fees_folio(fund_name, investor_name), parent_type: "AccountEntry", parent_id: bill)
end

Given("the fees lookup has a bill {string} of {int} on {string} in {string} shared with nobody") do |name, rupees, day, fund_name|
  fees_entry(cfo_fund(fund_name), name, "Non Deal Expense", day, rupees)
end

Given("the fees lookup has carry of {int} on {string} and {int} on {string} for {string} of {string}") do |before, first_day, now, last_day, investor_name, fund_name|
  folio = fees_folio(fund_name, investor_name)
  { first_day => before, last_day => now }.each { |day, rupees| fees_entry(folio.fund, "Estimated Carry", "NAV", day, rupees, folio:) }
end

When("I ask the fees lookup about the other firm's fund") do
  step %(I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": #{@other_fund.id}}')
end

Then("the fees lookup should list these rows:") do |table|
  expected = table.hashes
  actual = @mcp_payload.map { |row| expected.first.keys.index_with { |column| row[column].to_s } }
  expect(actual).to eq(expected)
end

Then("the fees lookup should not be offered to an investor") do
  @user.curr_role = "investor"
  expect(FundFeesTool.accessible_by?(@user)).to be(false)
end
