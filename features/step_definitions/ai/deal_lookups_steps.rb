# frozen_string_literal: true

# Steps for features/ai/mcp_server/deal_lookups.feature. The firms, deals and pipeline rows are made by the helpers of
# features/step_definitions/api/mcp_domain_tools_steps.rb.
module DealLookupsSteps
  def deal_lookup_cents(amount) = amount.delete(",").to_i * 100
  def deal_lookup_row(name) = DealInvestor.find_by!(investor_name: name)
  def deal_lookup_rows = JSON.parse(@mcp_tool_text).fetch("rows")
end
World(DealLookupsSteps)

# Before its investors are added: their steps' dates count from here
Given("the deal {string} began {int} days ago") do |name, days|
  Deal.find_by!(name:).update_columns(start_date: Date.current - days)
end

Given("{string} is {word} in the deal {string} with new shares of {string}, existing shares of {string} and last contact {int} days ago") do |investor, status, name, new_shares, existing, days|
  deal = Deal.find_by!(name:)
  primary = deal_lookup_cents(new_shares)
  secondary = deal_lookup_cents(existing)
  row = cov_pipeline_row(deal, investor, DealActivity.templates(deal).first.title, days, primary_cents: primary)
  row.update_columns(status:, secondary_investment_cents: secondary, total_amount_cents: primary + secondary)
end

Given("{string} declined the deal {string} for {string}, adding {string}") do |investor, name, reason, comment|
  row = DealInvestor.find_by!(deal: Deal.find_by!(name:), investor_name: investor)
  row.update_columns(status: "Declined", decline_reason: reason, decline_comment: comment)
end

Given("{string} has the user {string}, who was given access to the deal {string}") do |name, email, deal_name|
  deal = Deal.find_by!(name: deal_name)
  investor = deal_lookup_row(name).investor
  investor.investor_entity.permissions.set(:enable_deals)
  investor.investor_entity.save!(validate: false)
  user = FactoryBot.create(:user, entity: investor.investor_entity, email:, first_name: "Deal", last_name: "Contact")
  InvestorAccess.create!(investor:, user:, email:, first_name: "Deal", last_name: "Contact", approved: true, entity_id: investor.entity_id,
                         granted_by: @user.id, email_enabled: true)
  AccessRight.create!(owner: deal, entity_id: deal.entity_id, access_to_investor_id: investor.id)
end

When("the MCP client asks {string} about the deal {string} with {string}") do |tool, name, json|
  mcp_call_tool(tool, { "deal_id" => Deal.find_by!(name:).id }.merge(JSON.parse(json)))
end

When("the MCP client asks {string} about the pipeline row of {string}") do |tool, name|
  mcp_call_tool(tool, { "deal_investor_id" => deal_lookup_row(name).id })
end

Then("the deal summary says:") do |table|
  summary = JSON.parse(@mcp_tool_text).fetch("summary")
  expect(summary.slice(*table.rows_hash.keys).transform_values(&:to_s)).to eq(table.rows_hash)
end

Then("Jarvis never adds up the amounts of {string}") do |tool|
  %w[total_amount primary_amount secondary_investment fee].each { |column| expect(JarvisAnswerTable.additive?(tool, column)).to be(false) }
end

Then("only {string} is stagnant") do |name|
  expect(deal_lookup_rows.select { |row| row["stagnant"] }.pluck("investor_name")).to eq([name])
end

Then("a nudge on the deal {string} would reach only {string}, as Bulk Nudge says") do |deal_name, name|
  deal = Deal.find_by!(name: deal_name)
  reached = deal_lookup_rows.select { |row| row["nudge_would_reach"] == true }.pluck("investor_name")
  bulk_nudge = DealInvestorNudge.new(deal:, deal_investors: deal.deal_investors.to_a, user: @user).recipients
  expect(reached).to eq([name])
  expect(bulk_nudge.map { |row| row.deal_investor.investor_name }).to eq(reached)
end

Then("{string} is not offered {string}") do |email, names|
  offered = McpToolRegistry.for(User.find_by!(email:)).map(&:tool_name)
  expect(offered & names.split(", ")).to be_empty
end
