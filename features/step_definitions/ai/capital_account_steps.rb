# frozen_string_literal: true

# Steps for features/ai/mcp_server/capital_account.feature. Entries, runs and calls are written straight to their tables, as in the fees and positions
# lookups' steps, whose helpers are used here (fees_folio, fees_entry, fees_run, positions_call, positions_remittance).

# env.rb leaves allocation_runs out of the truncation
After("@capital_account") do
  AllocationRun.where(fund_id: @cfo_funds.values.map(&:id)).delete_all if @cfo_funds.present?
end

# April to June: 6 lakh called (4 paid), a fee of 20,000 and its tax. July to September: the same fee, 3,600 of interest, and the company 80,000 up
Given("the capital account of {string} in {string} has two quarters run to {string}") do |investor_name, fund_name, last_day|
  now = Date.parse(last_day)
  before = now.beginning_of_quarter - 1
  folio = fees_folio(fund_name, investor_name)
  fund = folio.fund
  [before, now].each { |day| fees_run(fund, day.beginning_of_quarter, day, nil) }
  positions_remittance(folio, positions_call(fund, "Call 1", approved: true, due: before - 30), called: 600_000, paid: 400_000)

  company = Investor.create!(entity_id: @entity.id, investor_name: "Kirana Co", primary_email: "kirana@example.com", category: "Portfolio Company")
  { before => [576_400, 500_000], now => [636_400, 580_000] }.each do |day, (closing, value)|
    { "Closing Capital" => ["Capital Account", closing], "Management Fee" => ["Expense", 20_000], "GST on Management Fee" => ["Expense", 3_600] }
      .each { |name, (type, amount)| fees_entry(fund, name, type, day.iso8601, amount, folio:) }
    { "Company FMV" => value, "Company Cost" => 500_000 }.each { |name, amount| fees_entry(fund, name, "Portfolio", day.iso8601, amount, folio:, parent_type: "Investor", parent_id: company.id) }
  end
  fees_entry(fund, "Interest on Deposits", "Income", (now - 10).iso8601, 3_600, folio:)
end

Given("the capital account of {string} in {string} stores {string} as {int}, {int} and {int} on {string}") do |investor_name, fund_name, name, quarter, year, start, day|
  folio = fees_folio(fund_name, investor_name)
  { "Quarterly" => quarter, "YTD" => year, "Since Inception" => start }.each { |period, amount| fees_entry(folio.fund, "#{period} #{name}", "Expense", day, amount, folio:, rule_for: "reporting") }
end

Given("the capital account of {string} in {string} closed at {int} on {string} and {int} on {string}") do |investor_name, fund_name, before, first_day, now, last_day|
  folio = fees_folio(fund_name, investor_name)
  { first_day => before, last_day => now }.each { |day, amount| fees_entry(folio.fund, "Closing Capital", "Capital Account", day, amount, folio:) }
end

Given("the capital account of {string} in {string} also keeps {string} at {int} on {string}") do |investor_name, fund_name, name, amount, day|
  folio = fees_folio(fund_name, investor_name)
  fees_entry(folio.fund, name, "Capital Account", day, amount, folio:)
end

Given("the capital account of {string} in {string} is called {int} on the first call and closes at {int} on {string}") do |investor_name, fund_name, called, closing, day|
  folio = fees_folio(fund_name, investor_name)
  positions_remittance(folio, CapitalCall.find_by!(fund: folio.fund, name: "Call 1").id, called:, paid: 0)
  fees_entry(folio.fund, "Closing Capital", "Capital Account", day, closing, folio:)
end

When("I ask for the capital account of the other firm's fund") do
  step %(I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": #{@other_fund.id}}')
end

Then("the capital account should have the lines:") do |table|
  table.hashes.each do |expected|
    row = @mcp_payload.find { |one| one["line"] == expected["line"] }
    expect(row).to be_present, "no line #{expected['line']} in #{@mcp_payload}"
    expect(row.slice(*expected.keys)).to eq(expected)
  end
end

Then("the capital account should not be open to an investor") do
  @user.curr_role = "investor"
  expect(InvestorPositionsTool.accessible_by?(@user)).to be(false)
  expect(CapitalAccount.for?(@user)).to be(false)
end
