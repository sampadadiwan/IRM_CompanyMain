# The assistants' compliance lookups — openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 8).
module ComplianceLookupWorld
  # Through the registry's own gate, as /mcp and the chat reach it: a lookup that isn't offered can't be called (X18, X19)
  def cmp_lookup(user, name, **)
    tool = McpToolRegistry.for(User.find(user.id)).find { |t| t.tool_name == name }
    return @cmp_answer = { "not_offered" => true } unless tool

    response = tool.call(server_context: { user:, entity: user.entity }, **)
    text = response.content.first[:text]
    @cmp_answer = JSON.parse(text)
  end

  def cmp_answer_rows
    return @cmp_answer if @cmp_answer.is_a?(Array)

    expect(@cmp_answer).not_to have_key("error")
    @cmp_answer["checks"] || @cmp_answer["rows"]
  end
end
World(ComplianceLookupWorld)

When(/^"([^"]*)" uses the lookup (\w+) with '(.*)'$/) do |name, lookup, json|
  cmp_lookup(cmp_user(name), lookup, **JSON.parse(json).symbolize_keys)
end

When(/^"([^"]*)" uses the lookup (\w+) for the fund "([^"]*)"$/) do |name, lookup, fund_name|
  cmp_lookup(cmp_user(name), lookup, fund_ids: [cmp_fund(fund_name).id])
end

When(/^"([^"]*)" uses the lookup get_compliance_item for "([^"]*)"$/) do |name, check|
  cmp_lookup(cmp_user(name), "get_compliance_item", compliance_item_id: cmp_item(check).id)
end

Then("the lookup's checks are {string}") do |checks|
  expect(cmp_answer_rows.pluck("check").sort).to eq(checks.split(", ").sort)
end

Then("every row of the lookup has {string}") do |fields|
  expect(cmp_answer_rows).not_to be_empty
  cmp_answer_rows.each { |row| fields.split(", ").each { |field| expect(row[field]).to be_present, "#{field} is missing in #{row}" } }
end

Then(/^the lookup's first row has (room_left|fund) "([^"]*)"$/) do |field, value|
  expect(cmp_answer_rows.first[field]).to eq(value)
end

Then(/^the lookup gives (\d+) rows?$/) do |count|
  expect(cmp_answer_rows.size).to eq(count.to_i)
end

Then("the lookup says who fails: {string}") do |list|
  expect(@cmp_answer["failing"].map { |f| f.values_at("name", "off_by", "since_the_approval").join(", ") }).to eq(list.split("; "))
end

Then("the lookup says {string} is not monitored") do |fund_name|
  expect(@cmp_answer["not_monitored"].pluck("fund")).to eq([fund_name])
  expect(@cmp_answer["not_monitored"].first["message"]).to start_with("Not monitored")
end

Then("the lookup reminds that it does not show a fund is compliant") do
  expect(@cmp_answer["reminder"]).to include("does not show that a fund is compliant")
end

Then("every row of the lookup is of {string} and out of date") do |date|
  expect(cmp_answer_rows).not_to be_empty
  expect(cmp_answer_rows.map { |r| r.values_at("result_of", "out_of_date") }.uniq).to eq([[date, true]])
end

Then("the lookup is refused, naming {string}") do |allowed|
  expect(@cmp_answer).to be_a(Hash)
  expect(@cmp_answer["error"]).to include(allowed)
end

Then("no compliance lookup is offered to {string}") do |name|
  user = User.find(cmp_user(name).id)
  offered = McpToolRegistry.for(user).map(&:tool_name)
  %w[list_compliance_items get_compliance_item list_compliance_limits list_compliance_duties list_compliance_requests
     list_compliance_rules check_company_room compare_compliance_results get_compliance_setup].each do |lookup|
    expect(offered).not_to include(lookup)
    # Even handed the tool directly, the screens' own policies give nothing back
    expect(cmp_lookup(user, lookup)).to eq("not_offered" => true)
  end
end

Then(/^the lookup finds nothing(?: for "([^"]*)")?$/) do |check|
  if check
    expect(@cmp_answer["error"]).to include(McpRecordLookup::NOT_FOUND)
  else
    expect(@cmp_answer["error"]).to eq("No fund found, or no access")
  end
end

# ── Rules, room, changes and setup (Dec 27, 2026) ───────────────────────────────────────────
When(/^"([^"]*)" asks (check_company_room|compare_compliance_results) about "([^"]*)" with '(.*)'$/) do |name, lookup, fund_name, json|
  cmp_lookup(cmp_user(name), lookup, fund_id: cmp_fund(fund_name).id, **JSON.parse(json).symbolize_keys)
end

# "limits.0.limit" reads into the answer; the text may be a part of what is there
Then("the lookup's answer has:") do |table|
  table.hashes.each do |row|
    found = row["where"].split(".").reduce(@cmp_answer) { |part, key| part.is_a?(Array) ? part[key.to_i] : part&.fetch(key, nil) }
    expect(found.is_a?(String) ? found : found.to_json).to include(row["what"]), "#{row['where']}: #{found.inspect}"
  end
end

Then("the lookup's answer does not have {string}") do |words|
  expect(@cmp_answer.to_json).not_to include(words)
end

Then("the lookup answers {string}") do |words|
  expect(@cmp_answer["error"] || @cmp_answer["message"]).to include(words)
end

Then("no compliance result was stored for the answer") do
  expect(ComplianceResult.count).to eq(0)
end

Given("the {string} purchase was a note that became shares counted at the same cost") do |company|
  note = cmp[:investments].fetch(company)
  # The first lot is all converted, so nothing of it is left; the shares are a second lot at the same cost (StockConverter)
  note.update_columns(net_quantity: 0, net_amount_cents: 0)
  shares = cmp_invest!(note.fund, company, note.amount_cents / 100, note.investment_date)
  shares.update_columns(net_quantity: shares.quantity, net_amount_cents: shares.amount_cents, conversion_date: Date.new(2026, 9, 3))
  # A conversion always goes from one instrument to another, and the database insists both exist
  from, to = ["Bridge note", "Equity"].map do |name|
    InvestmentInstrument.create!(name:, entity_id: note.entity_id, portfolio_company_id: note.portfolio_company_id, currency: "INR", category: "Unlisted", sub_category: name)
  end
  now = Time.current
  StockConversion.insert!({ entity_id: note.entity_id, fund_id: note.fund_id, from_portfolio_investment_id: note.id, to_portfolio_investment_id: shares.id, from_instrument_id: from.id, to_instrument_id: to.id,
                            from_quantity: note.quantity, to_quantity: shares.quantity, conversion_date: Date.new(2026, 9, 3), created_at: now, updated_at: now })
end

# ── The gold questions' records ─────────────────────────────────────────────────────────────
Given("the gold compliance records are built twice") do
  JarvisDemoSeed.new.seed
  2.times { JarvisDemoSeed.new.build_scenario("fund_compliance") }
end

Then("the lookups hold the answers to gold questions G606 to G610") do
  meera = User.find_by!(entity_id: Entity.find_by!(name: JarvisDemoSeed::FIRM).id, first_name: "Meera")
  # G606 — close to a limit, and by how much
  cmp_lookup(meera, "list_compliance_limits", close_to_limit: true)
  expect(cmp_answer_rows.map { |r| r.values_at("fund", "check", "room_left") }).to eq([["Fund VII", "Largest investor's share", "₹1.00 cr left"]])
  # G607 — who is below the minimum
  open_item = cmp_lookup(meera, "list_compliance_items", state: "open")
  expect(open_item.pluck("check")).to eq(["Minimum commitment"])
  expect(cmp_lookup(meera, "get_compliance_item", compliance_item_id: open_item.first["id"])["failing"].pluck("name")).to eq(["Gita Nair", "Kavita Desai"])
  # G608 — accepted, and until when
  expect(cmp_lookup(meera, "list_compliance_items", state: "explained").map { |r| [r["check"], r["accepted_until"].present?] }).to eq([["Investors in the fund", true]])
  # G609 — waiting for Meera
  expect(cmp_lookup(meera, "list_compliance_requests", for_me: true).map { |r| r.values_at("check", "asked_by") }).to eq([["Largest investor's share", "Arjun Mehta"]])
  # G610 — nothing watches Fund II
  fund_two = Fund.find_by!(entity_id: meera.entity_id, name: "Fund II")
  expect(cmp_lookup(meera, "list_compliance_limits", fund_ids: [fund_two.id])["not_monitored"].pluck("fund")).to eq(["Fund II"])
end
