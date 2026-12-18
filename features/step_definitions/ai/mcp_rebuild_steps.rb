# frozen_string_literal: true

# Steps for features/ai/mcp_server/mcp_rebuild_tools.feature (add-jarvis-slow-brain phase 4): the two rebuild tools, called over /mcp
# with a bearer token (mcp_call_tool, mcp_coverage_tools_steps.rb). Amounts are in cents as the ledger stores them.
module McpRebuildSteps
  FEE_FORMULA = "rate = @rate\nbase = capital_commitment.committed_amount_cents\ndays = (@end_date - @start_date).to_i + 1\n" \
                "fee = rate * base * days / 365\nadjustment = late_adjustment\nfee - adjustment"

  def rb_fund(entity = @entity) = (@rb_funds ||= {})[entity.id] ||= FactoryBot.create(:fund, entity: entity, name: "Fund II", currency: "INR")

  def rb_commitment(investor_name, entity: @entity, committed: 0)
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{investor_name} Family #{SecureRandom.hex(2)}")
    investor = FactoryBot.create(:investor, entity: entity, investor_entity: investor_entity, investor_name: investor_name)
    commitment = FactoryBot.create(:capital_commitment, fund: rb_fund(entity), entity: entity, investor: investor, folio_id: "#{investor_name.parameterize}-1")
    commitment.update_columns(committed_amount_cents: committed * 100)
    commitment
  end

  # One fee entry whose run recorded the working of 2.25% × ₹56,00,00,000 × 92 / 365 less an adjustment
  def rb_fee_entry(commitment, recorded:, formula: FEE_FORMULA, breakdown: nil)
    breakdown ||= { "rate" => 0.0225, "base" => 56_000_000_000, "days" => 92, "rate * base * days / 365" => 317_589_041, "fee" => 317_589_041,
                    "late_adjustment" => 2_589_041, "adjustment" => 2_589_041, "@start_date" => "2026-07-01", "@end_date" => "2026-09-30" }
    AccountEntry.create!(entity_id: commitment.entity_id, fund_id: commitment.fund_id, name: "Management Fee", entry_type: "Fee", generated: true,
                         cumulative: false, reporting_date: Date.new(2026, 9, 30), amount_cents: recorded * 100, folio_id: commitment.folio_id,
                         capital_commitment_id: commitment.id, explanation: [formula, breakdown.to_json])
  end

  def rb_remittance(commitment, call_name, called:, verified:)
    call = FactoryBot.create(:capital_call, fund: commitment.fund, entity: commitment.entity, name: call_name)
    remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund: commitment.fund, entity: commitment.entity, investor: commitment.investor,
                                                       capital_commitment: commitment, status: verified ? "Paid" : "Pending", folio_id: commitment.folio_id)
    remittance.save!(validate: false)
    remittance.update_columns(call_amount_cents: called * 100, collected_amount_cents: verified ? called * 100 : 0, verified: verified)
    commitment.update_columns(call_amount_cents: commitment.capital_remittances.sum(:call_amount_cents),
                              collected_amount_cents: commitment.capital_remittances.where(verified: true).sum(:collected_amount_cents))
    remittance
  end
end
World(McpRebuildSteps)

Given("Kotak's Q3 fee entry of {int} rupees was recorded from 2.25% of 56,00,00,000 rupees for 92 days less an adjustment") do |rupees|
  @rb_entry = rb_fee_entry(rb_commitment("Kotak Family Office", committed: 560_000_000), recorded: rupees)
end

Given("Kotak's Q3 fee entry was recorded from a formula with nested conditions") do
  formula = "fee = if @flag then 1 else 2 end\nfee"
  @rb_entry = rb_fee_entry(rb_commitment("Kotak Family Office", committed: 560_000_000), recorded: 3_150_000, formula: formula,
                                                                                         breakdown: { "fee" => 1 })
end

Given("Kotak's Q3 fee entry has no breakdown recorded") do
  entry = rb_fee_entry(rb_commitment("Kotak Family Office", committed: 560_000_000), recorded: 3_150_000)
  entry.update_columns(explanation: [McpRebuildSteps::FEE_FORMULA])
  @rb_entry = entry
end

Given("Blue Peak has a fee entry of {int} rupees") do |rupees|
  @blue_peak = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Blue Peak")
  @rb_other_entry = rb_fee_entry(rb_commitment("Zephyr Capital", entity: @blue_peak, committed: 100_000_000), recorded: rupees)
end

Given("Arora Holdings committed {int} rupees to Fund II, called {int} rupees verified in Call 3 and {int} rupees unverified in Call 4") do |committed, call3, call4|
  @rb_commitment = rb_commitment("Arora Holdings", committed: committed)
  rb_remittance(@rb_commitment, "Call 3", called: call3, verified: true)
  rb_remittance(@rb_commitment, "Call 4", called: call4, verified: false)
end

Given("Blue Peak has a commitment of {int} rupees") do |committed|
  @blue_peak = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Blue Peak")
  @rb_other_commitment = rb_commitment("Zephyr Capital", entity: @blue_peak, committed: committed)
end

When("the MCP client rebuilds Kotak's fee entry") do
  mcp_call_tool("recompute_account_entry", { "id" => @rb_entry.id, "reporting_date" => "2026-09-30" })
end

When("the MCP client rebuilds Blue Peak's fee entry") do
  mcp_call_tool("recompute_account_entry", { "id" => @rb_other_entry.id, "reporting_date" => "2026-09-30" })
end

When("the MCP client explains Arora's commitment balance") do
  mcp_call_tool("explain_commitment_balance", { "capital_commitment_id" => @rb_commitment.id })
end

When("the MCP client explains Blue Peak's commitment balance") do
  mcp_call_tool("explain_commitment_balance", { "capital_commitment_id" => @rb_other_commitment.id })
end

Then("the rebuilt entry reads {string} for recomputed, {string} for recorded and {string} for difference") do |recomputed, recorded, difference|
  reply = JSON.parse(@mcp_tool_text)
  expect([reply["recomputed"], reply["recorded"], reply["difference"]]).to eq([recomputed, recorded, difference])
end

Then("the rebuilt entry has {int} lines") do |count|
  expect(JSON.parse(@mcp_tool_text)["lines"].size).to eq(count)
end

Then("the rebuilt entry was not rebuilt") do
  reply = JSON.parse(@mcp_tool_text)
  expect(reply["rebuilt"]).to be(false)
  expect(reply).not_to have_key("recomputed")
end

Then("the balance reads committed {string}, called {string}, collected {string} and uncalled {string}") do |committed, called, collected, uncalled|
  reply = JSON.parse(@mcp_tool_text)
  expect([reply["committed"], reply["called"], reply["collected"], reply["uncalled"]]).to eq([committed, called, collected, uncalled])
end

Then("the balance lists {int} remittances") do |count|
  expect(JSON.parse(@mcp_tool_text)["remittances"].size).to eq(count)
end
