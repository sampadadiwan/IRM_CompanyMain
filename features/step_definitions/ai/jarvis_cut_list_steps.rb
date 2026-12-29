# frozen_string_literal: true

# Lists that return only part of what matched (features/ai/jarvis/jarvis_cut_lists.feature)
Then("the cut answer says {int} of {int} rows with no totals") do |returned, total|
  summary = jarvis_for_model["summary"]
  expect(summary.values_at("rows_returned", "row_count", "truncated")).to eq([returned, total, true])
  expect(summary["totals"]).to eq({})
  expect(summary["note"]).to include("aggregate")
end

Then("the lookup {string} did not record a total of its rows as a figure") do |call_ref|
  entry = JarvisResultCache.read(jarvis_session_of(@user), call_ref)
  part = entry["rows"].sum { |row| BigDecimal(row["due_amount"].gsub(/[^\d.]/, "")) }
  expect(JarvisLookup.find_by!(call_ref:).figures.map(&:to_f)).not_to include(part.to_f)
end

Then("the answer for the model is not marked as cut") do
  expect(jarvis_for_model["summary"].keys).not_to include("truncated", "rows_returned")
  expect(jarvis_for_model["summary"]["totals"]).to have_key("due_amount")
end

When("the {string} MCP lookup is run for Meera with a limit of {int}") do |tool, limit|
  klass = McpToolRegistry.for(@user).find { |candidate| candidate.tool_name == tool }
  @mcp_parts = klass.call(server_context: { user: @user, entity: @user.entity }, limit:, **(tool == "list_capital_remittances" ? { query: { capital_call_id_eq: @call4.id } } : {})).content
end

Then("the MCP rows are a plain list of {int}") do |count|
  rows = JSON.parse(@mcp_parts.first[:text])
  expect(rows).to be_an(Array)
  expect(rows.size).to eq(count)
end

Then("the MCP notice says {int} of {int} rows") do |returned, total|
  expect(JSON.parse(@mcp_parts.second[:text])).to include("truncated" => true, "returned" => returned, "total_count" => total)
end

When("the Fund Assistant lists Meera's capital remittances with a limit of {int}") do |limit|
  rows = FundAssistantDataManager.new(user: @user).list_capital_remittances(query: { capital_call_id_eq: @call4.id }, limit:)
  @assistant_text = CutList.text(rows)
end

Then("the assistant text says {int} of {int} rows") do |returned, total|
  expect(@assistant_text).to include(%("returned":#{returned},"total_count":#{total}))
end
