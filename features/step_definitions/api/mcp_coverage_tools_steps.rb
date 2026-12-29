# frozen_string_literal: true

# Steps for features/api/mcp_coverage_tools.feature (add-support-assistant phases 5–7). Tools are called
# over POST /mcp with the user's bearer token (McpHttpClient, mcp_transport_steps.rb).

module McpCoverageToolsSteps
  # Calls one tool over /mcp and keeps its text result
  def mcp_call_tool(name, arguments)
    @mcp_client ||= McpHttpClient.new(@mcp_token)
    # Kept so a query-budget step can repeat the same call in-process (add-support-assistant-coverage)
    @mcp_last_call = [name, arguments]
    @mcp_response = @mcp_client.rpc("tools/call", params: { name:, arguments: })
    reply = JSON.parse(@mcp_response.body)
    expect(reply["error"]).to be_nil, "JSON-RPC error: #{reply['error']}"
    @mcp_tool_text = Array(reply.dig("result", "content")).pluck("text").join("\n")
  end

  def cov_investor(name) = Investor.find_by!(investor_name: name)
end
World(McpCoverageToolsSteps)

Given("Golden Angels has the investor {string} in {string} with a verified KYC expiring on {string}") do |name, city, expiry|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family")
  investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: name, city:)
  FactoryBot.create(:investor_kyc, entity: @entity, investor:, full_name: name, verified: true, kyc_type: "individual",
                                   expiry_date: Date.iso8601(expiry))
end

Given("Blue Peak, another firm, has the investor {string} and the formula {string}") do |investor_name, formula_name|
  @blue_peak = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Blue Peak")
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{investor_name} Trust")
  FactoryBot.create(:investor, entity: @blue_peak, investor_entity:, investor_name:)
  fund = FactoryBot.create(:fund, entity: @blue_peak, name: "Blue Peak Fund I")
  FactoryBot.create(:fund_formula, entity: @blue_peak, fund:, name: formula_name, enabled: true)
end

Given("Ravi Menon was sent the notice {string} which bounced") do |subject|
  user = FactoryBot.create(:user, entity: cov_investor("Ravi Menon").investor_entity, first_name: "Ravi", last_name: "Menon")
  event = Noticed::Event.create!(record: cov_investor("Ravi Menon"), params: { entity_id: @entity.id })
  Noticed::Notification.create!(event:, recipient: user, subject:, email_sent: true, bounced_at: 1.day.ago, bounce_type: "Permanent",
                                entity_id: @entity.id)
end

Given("an email to {string} bounced on {string}") do |email, date|
  EmailBounceEvent.create!(entity_id: @entity.id, event_type: "bounce", bounce_type: "Permanent", recipient_email: email,
                           diagnostic_code: "550 mailbox unavailable", occurred_at: Time.zone.parse("#{date} 10:00"))
end

Given("Golden Angels has an allocation run for {string} to {string} that succeeded") do |from, to|
  fund = Fund.find_by(entity: @entity) || FactoryBot.create(:fund, entity: @entity, name: "Golden Angels Fund I")
  # Inserted directly: creating a run through the model queues the run itself
  AllocationRun.insert_all!([{ entity_id: @entity.id, fund_id: fund.id, user_id: @user.id, start_date: from, end_date: to,
                               status: "Success", created_at: Time.current, updated_at: Time.current }])
end

Given("Golden Angels has the formula {string} described {string}") do |name, description|
  fund = Fund.find_by(entity: @entity) || FactoryBot.create(:fund, entity: @entity, name: "Golden Angels Fund I")
  FactoryBot.create(:fund_formula, entity: @entity, fund:, name:, description:, enabled: true)
end

Given("Golden Angels has the approval {string} with {int} approved and {int} pending") do |title, approved, pending|
  approval = FactoryBot.create(:approval, entity: @entity, title:)
  approval.update_columns(approved_count: approved, pending_count: pending)
end

Given("Golden Angels uploaded {string} with {int} rows, {int} failing with {string}") do |name, rows, failed, message|
  # Inserted directly: creating an upload through the model starts the import
  ImportUpload.insert_all!([{ name:, entity_id: @entity.id, owner_type: "Entity", owner_id: @entity.id, user_id: @user.id,
                              import_type: "InvestorKyc", status: "Done", total_rows_count: rows,
                              processed_row_count: rows - failed, failed_row_count: failed,
                              row_errors: [{ "row" => 3, "error" => message }],
                              created_at: Time.current, updated_at: Time.current }])
end

Given("Ravi Menon's city was changed to {string}") do |city|
  cov_investor("Ravi Menon").update!(city:)
end

def unverified_or_verified_kyc(name, verified)
  investor = FactoryBot.create(:investor, entity: @entity, investor_name: name,
                                          investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"))
  kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor:, full_name: name, kyc_type: "individual")
  kyc.update_columns(verified:)
  kyc
end

Given("Golden Angels Fund I has an unverified KYC for {string} and a verified KYC for {string}") do |unverified, verified|
  @fund_one = FactoryBot.create(:fund, entity: @entity, name: "Golden Angels Fund I")
  [[unverified, false], [verified, true]].each do |name, state|
    kyc = unverified_or_verified_kyc(name, state)
    FactoryBot.create(:capital_commitment, fund: @fund_one, entity: @entity, investor: kyc.investor, folio_id: "F-#{kyc.id}")
              .update_columns(investor_kyc_id: kyc.id)
  end
end

Given("Golden Angels has an unverified KYC for {string} outside Fund I") do |name|
  unverified_or_verified_kyc(name, false)
end

When("the MCP client calls {string} for the unverified KYCs of Fund I") do |name|
  step %(the MCP client calls "#{name}" with '#{{ fund_ids: [@fund_one.id], query: { verified_eq: false } }.to_json}')
end

Given("the CKYC check of {string} failed") do |name|
  kyc = InvestorKyc.find_by!(full_name: name)
  kyc.update_columns(json_fields: (kyc.json_fields || {}).merge("ckyc_status" => "Failed"))
end

Given("Golden Angels filters individual KYCs by the custom field {string}, which is {string} for {string}") do |label, value, name|
  form_type = FormType.find_or_create_by!(entity: @entity, name: "IndividualKyc", tag: "Default")
  field = FormCustomField.create!(form_type:, name: FormCustomField.to_name(label), label:, field_type: "TextField", filter_in_search: true, position: 1)
  kyc = InvestorKyc.find_by!(full_name: name)
  kyc.update_columns(json_fields: (kyc.json_fields || {}).merge(field.name => value))
end

When("the MCP client calls {string} for Fund I") do |name|
  mcp_call_tool(name, { "fund_ids" => [@fund_one.id] })
end

When("the MCP client calls {string} with {string}") do |name, json|
  mcp_call_tool(name, JSON.parse(json))
end

When("the MCP client calls {string} with the investor {string}") do |name, investor_name|
  mcp_call_tool(name, { "record_type" => "Investor", "record_id" => cov_investor(investor_name).id })
end

When("the MCP client calls {string} with Blue Peak's investor {string}") do |name, investor_name|
  mcp_call_tool(name, { "record_type" => "Investor", "record_id" => cov_investor(investor_name).id })
end

When("the MCP client calls {string} for the formula {string}") do |name, formula_name|
  mcp_call_tool(name, { "id" => FundFormula.find_by!(name: formula_name).id })
end

Then("the tool result names {string}") do |text|
  expect(@mcp_tool_text).to include(text), "expected the tool result to name #{text.inspect}; it was: #{@mcp_tool_text.to_s.truncate(3000)}"
end

Then("the tool result does not name {string}") do |text|
  expect(@mcp_tool_text).not_to include(text)
end

Then("the tool result is an error naming {string}") do |text|
  expect(JSON.parse(@mcp_tool_text)).to include("error")
  expect(@mcp_tool_text).to include(text)
end

Then("the tool result has no field named like {string}") do |words|
  # Top-level keys, and the changed fields of a history row (its "fields" hash)
  keys = Array(JSON.parse(@mcp_tool_text)).flat_map do |row|
    next [] unless row.is_a?(Hash)

    row.keys + (row["fields"].is_a?(Hash) ? row["fields"].keys : [])
  end.uniq
  words.split(", ").each { |word| expect(keys.grep(/#{word}/i)).to be_empty, "#{word} in #{keys}" }
end

Given("Ravi Menon's KYC address was changed to {string}") do |address|
  InvestorKyc.find_by!(investor: cov_investor("Ravi Menon")).update!(address:)
end

When("the MCP client calls {string} with the KYC of {string}") do |name, investor_name|
  kyc = InvestorKyc.find_by!(investor: cov_investor(investor_name))
  mcp_call_tool(name, { "record_type" => "InvestorKyc", "record_id" => kyc.id })
end

# X49 — no longer a company admin: an employee with no access rights on any fund
Given("Meera is an employee with no fund access") do
  @user.remove_role(:company_admin)
  @user.add_role(:employee)
  @user.update!(curr_role: "employee")
end

# X50 — the investor persona, with the investor role allowed to use MCP
Given("Meera works as an investor") do
  @user.add_role(:investor)
  @user.update!(curr_role: "investor")
  setting = @entity.entity_setting
  setting.mcp_allowed_roles_list = setting.mcp_allowed_roles_list | ["investor"]
  setting.save!
end

Given("the MCP switch {string} is off for Golden Angels") do |switch|
  case switch
  when "CapHive permission"
    @entity.permissions.unset(:enable_mcp)
    @entity.save!(validate: false)
  when "the firm's own switch" then @entity.entity_setting.update!(mcp_enabled: false)
  when "Meera's role"
    setting = @entity.entity_setting
    setting.mcp_allowed_roles_list = ["investor"]
    setting.save!
  else raise "unknown switch #{switch}"
  end
end

# ---- An LP of another firm's fund (X62, X63) -------------------------------------------------------------

# X62, X63 — Zoya's own firm (an Investor-type entity) has MCP on for investors, and Zoya is an approved LP
# contact of Blue Peak's fund: she may open the fund, so the record lookup passes and only the tools'
# own scoping decides what she reads.
Given("Blue Peak's LP {string} has an MCP token and can open Blue Peak's fund") do |name|
  investor = cov_investor(name)
  fund = Fund.find_by!(entity: @blue_peak)
  first_name, last_name = name.split(" ", 2)
  lp_firm = investor.investor_entity
  @lp_user = FactoryBot.create(:user, entity: lp_firm, first_name:, last_name:)
  # setup_defaults gives an Investor-type firm's user the investor persona — the case being tested
  expect(@lp_user.reload.curr_role).to eq("investor")

  # Blue Peak's fund is shared with Zoya's folio, and Zoya is its approved contact
  AccessRight.create!(entity_id: @blue_peak.id, owner: fund, access_to_investor_id: investor.id, metadata: "Investor")
  InvestorAccess.create!(entity: @blue_peak, investor:, first_name:, last_name:, email: @lp_user.email, granter: @lp_user,
                         approved: true)

  # The LP's own firm switched AI client access on for its investors (all four MCP gates pass)
  lp_firm.permissions.set(:enable_mcp)
  lp_firm.save!(validate: false)
  setting = lp_firm.entity_setting || lp_firm.build_entity_setting
  setting.mcp_allowed_roles_list = ["investor"]
  setting.update!(mcp_enabled: true)

  app = Doorkeeper::Application.create!(name: "Cucumber LP MCP client", redirect_uri: "https://localhost/callback", scopes: "read")
  @mcp_token = Doorkeeper::AccessToken.create!(application: app, resource_owner_id: @lp_user.id, entity_id: lp_firm.id,
                                               scopes: "read", expires_in: 1.hour.to_i).plaintext_token
  # The client is built on the next call, with Zoya's token
  @mcp_client = nil
end

# X62 — one event about the fund, notified to a Blue Peak partner and to the LP
Given("Blue Peak sent {string} to its partner {string} and {string} to the LP about its fund") do |staff_subject, staff_name, lp_subject|
  first_name, last_name = staff_name.split(" ", 2)
  partner = FactoryBot.create(:user, entity: @blue_peak, first_name:, last_name:)
  event = Noticed::Event.create!(record: Fund.find_by!(entity: @blue_peak), params: { entity_id: @blue_peak.id })
  Noticed::Notification.create!(event:, recipient: partner, subject: staff_subject, email_sent: true, entity_id: @blue_peak.id)
  Noticed::Notification.create!(event:, recipient: @lp_user, subject: lp_subject, email_sent: true, entity_id: @blue_peak.id)
end

# X63 — a change Blue Peak made to its own fund (an audit owned by Blue Peak)
Given("Blue Peak renamed its fund to {string}") do |name|
  Fund.find_by!(entity: @blue_peak).update!(name:)
end

When("the MCP client calls {string} with Blue Peak's fund") do |name|
  mcp_call_tool(name, { "record_type" => "Fund", "record_id" => Fund.find_by!(entity: @blue_peak).id })
end

# An empty list, not an error: the record was found, and nothing in it is the caller's to read
Then("the tool result is an empty list") do
  data = JSON.parse(@mcp_tool_text)
  # A fixed-filter lookup wraps its rows ({rows:, limited:}, McpFixedListSupport#fixed_list)
  expect(data.is_a?(Hash) ? data["rows"] : data).to eq([]), "expected no rows; it was: #{@mcp_tool_text.to_s.truncate(1000)}"
end
