# frozen_string_literal: true

# Steps for features/ai/mcp_server/check_fund_formulas.feature. Rules, runs and entries are inserted straight into their tables, as in
# fund_fees_lookup_steps.rb (whose helpers this uses): the lookup only reads what is stored, and nothing may run a rule.

Given("the formula check has {string} in {string} with {int} percent of the fund since {string}") do |investor_name, fund_name, percent, day|
  step %(the fees lookup has "#{investor_name}" in "#{fund_name}" with #{percent * 1000} committed on "#{day}")
  fees_folio(fund_name, investor_name).update_columns(percentage: percent)
end

Given("the formula check's {string} has these rules:") do |fund_name, table|
  own = { entity_id: @entity.id, fund_id: cfo_fund(fund_name).id, rule_type: "GenerateAccountEntry", tag_list: nil, **fees_stamp }
  table.hashes.each do |row|
    FundFormula.insert!({ **own, **row.symbolize_keys.transform_values(&:presence).compact, sequence: row["sequence"].to_i, enabled: row["enabled"] == "yes" })
  end
end

Given("the formula check's {string} has a finished run from {string} to {string}") do |fund_name, from, to|
  fees_run(cfo_fund(fund_name), from, to, "")
end

Given("the formula check's run of {string} to {string} wrote {string} of {int} for {string}") do |fund_name, day, name, rupees, investor_name|
  fund = cfo_fund(fund_name)
  rule = FundFormula.find_by!(fund_id: fund.id, name:)
  fees_entry(fund, name, rule.entry_type, day, rupees, folio: fees_folio(fund_name, investor_name), fund_formula_id: rule.id, allocation_run_id: AllocationRun.where(fund_id: fund.id, end_date: day).pick(:id))
end

# Through the model, so the change history has it as the screen's toggle leaves it
Given("the formula check's rule {string} of {string} was switched off by the user") do |name, fund_name|
  rule = FundFormula.find_by!(fund_id: cfo_fund(fund_name).id, name:)
  Audited.audit_class.as_user(@user) { rule.update!(enabled: false) }
end

When("I ask the formula check about the other firm's fund") do
  step %(I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": #{@other_fund.id}}')
end

Then("the formula check's rows should read:") do |table|
  expected = table.hashes
  actual = @mcp_payload.fetch("rows").map { |row| expected.first.keys.index_with { |column| row[column].to_s } }
  expect(actual).to eq(expected)
end

Then("the formula check should not be offered to an investor") do
  @user.curr_role = "investor"
  expect(CheckFundFormulasTool.accessible_by?(@user)).to be(false)
end
