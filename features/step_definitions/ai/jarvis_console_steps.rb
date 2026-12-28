# frozen_string_literal: true

# Steps for the Jarvis Console features (openspec/changes/add-jarvis-console, lld.md › Test Plumbing): comparison tables,
# charts, tiles, house rules, name resolution, briefing. Same text harness as jarvis_steps.rb (the browser's relay posted
# directly); Gemini is never called. Lookups the console's builders draw from are written straight into the result cache
# in the shape the tool returned them, so a scenario does not have to build 120 KPI records to test a pivot.
module JarvisConsoleSteps
  # A lookup as the cache holds it: every value a scalar, money and dates as the tool wrote them
  def jarvis_cache_lookup(call_ref, tool, rows, total: rows.size)
    session = jarvis_session_of(@user)
    columns = rows.first.keys
    JarvisResultCache.write(session, call_ref, { tool:, args: {}, columns:, rows:, total:, fetched_at: Time.current.iso8601 })
  end

  # Month-ends, from..to inclusive, as the KPI tool writes as_of in the "en" locale
  def jarvis_month_ends(from, to)
    first = Date.strptime(from, "%d/%m/%Y").end_of_month
    last = Date.strptime(to, "%d/%m/%Y").end_of_month
    list = []
    month = first
    while month <= last
      list << month
      month = (month + 1.month).end_of_month
    end
    list
  end

  def jarvis_kpi_row(company, as_of, value, name: "Revenue")
    { "portfolio_company" => company, "as_of" => as_of.is_a?(Date) ? I18n.l(as_of) : as_of, "name" => name, "value" => value.to_s }
  end

  def jarvis_screen = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"])

  # The table as drawn: the heading row, the body rows, then the Total row
  def jarvis_table_cells
    fragment = jarvis_screen
    [fragment.css("thead tr"), fragment.css("tbody tr"), fragment.css("tfoot tr")].flat_map do |rows|
      rows.map { |row| row.css("th, td").map { |cell| cell.text.strip } }
    end
  end

  def jarvis_pivot_args(call_ref, rows, across, value, title: nil)
    { "call_ref" => call_ref, "pivot" => { "rows" => rows.split(",").map(&:strip), "across" => across, "value" => value }, "title" => title }.compact
  end
end

World(JarvisConsoleSteps)

# ── Seeding the cache ──

# | portfolio_company | as_of | name | value |  — the rows of a KPI lookup
Given("Meera's lookup {string} of {string} holds:") do |call_ref, tool, table|
  jarvis_cache_lookup(call_ref, tool, table.hashes.map { |row| row.transform_values { |value| value.empty? ? nil : value } })
end

# H101 — Revenue of three companies, 31/03/2026 and 30/06/2026
Given("Meera's lookup {string} holds the quarterly Revenue of the three companies") do |call_ref|
  quarters = ["31/12/2025", "31/03/2026", "30/06/2026", "30/09/2026"]
  figures = { "Saffron Foods" => [39.0, 42.0, 47.5, 51.0], "Kestrel Labs" => [19.0, 18.2, 16.9, 17.4], "Nilgiri Health" => [8.1, 9.4, 12.1, 13.0] }
  rows = figures.flat_map { |company, values| quarters.zip(values).map { |quarter, value| jarvis_kpi_row(company, quarter, value) } }
  @jarvis_all_quarters = rows
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

Given("Meera's lookup {string} holds only the quarters {string} and {string} of that Revenue") do |call_ref, first, second|
  rows = @jarvis_all_quarters.select { |row| [first, second].include?(row["as_of"]) }
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

Given("Meera's lookup {string} holds the Revenue of {string} for each month from {string} to {string}") do |call_ref, company, from, to|
  rows = jarvis_month_ends(from, to).each_with_index.map { |month, index| jarvis_kpi_row(company, month, 10 + index) }
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

Given("Meera's lookup {string} holds a duplicate Revenue of {string} for 31\\/03\\/2026") do |call_ref, company|
  rows = jarvis_month_ends("31/07/2025", "30/09/2026").each_with_index.map { |month, index| jarvis_kpi_row(company, month, 10 + index) }
  rows << jarvis_kpi_row(company, "31/03/2026", "14.2")
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

# E101 — {int} companies across {int} months, every cell filled
Given("Meera's lookup {string} holds {int} companies with Revenue for {int} months") do |call_ref, companies, months|
  rows = Array.new(companies) { |c| Array.new(months) { |m| jarvis_kpi_row("Company #{format('%02d', c)}", Date.new(2026, m + 1, 1).end_of_month, 1 + c + m) } }.flatten
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

# Revenue of several companies for a number of month-ends
Given("Meera's lookup {string} holds the Revenue of {int} companies for {int} months") do |call_ref, companies, months|
  rows = Array.new(companies) { |c| Array.new(months) { |m| jarvis_kpi_row("Company #{format('%02d', c)}", Date.new(2026, m + 1, 1).end_of_month, 1 + c + m) } }.flatten
  jarvis_cache_lookup(call_ref, "list_portfolio_kpis", rows)
end

# E110 — {int} rows come through the real runner (the KPI tool answers {int} rows), so the cache must keep them all
Given("the KPI tool will answer {int} companies for {int} months") do |companies, months|
  rows = Array.new(companies) { |c| Array.new(months) { |m| { portfolio_company: "Company #{format('%02d', c)}", as_of: I18n.l(Date.new(2026, m + 1, 1).end_of_month), name: "Revenue", value: "#{1 + c + m}.0" } } }.flatten
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return(rows)
end

# E112 — rows that together exceed the 256 KB cap
Given("the KPI tool will answer {int} rows of about {int} KB each") do |count, kilobytes|
  rows = Array.new(count) { |i| { portfolio_company: "Company #{format('%03d', i)}", as_of: "31/03/2026", name: "Revenue", value: "#{i}.0", notes: "x" * (kilobytes * 1000) } }
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return(rows)
end

# One investor with one commitment, called in both calls (jarvis_remittance would make a second investor of the same name)
Given("Demo Capital has remittances of {string} and {string} for {string}:") do |first_call, second_call, fund_name, table|
  fund = jarvis_fund(fund_name)
  firm = fund.entity
  calls = [first_call, second_call].map { |name| jarvis_call(fund, name) }
  table.hashes.each do |row|
    investor = FactoryBot.create(:investor, entity: firm, investor_name: row["investor"],
                                            investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{row['investor']} Family"))
    commitment = FactoryBot.create(:capital_commitment, fund:, entity: firm, investor:, folio_id: "F-#{row['investor'].parameterize}")
    calls.zip([first_call, second_call]).each do |call, name|
      remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund:, entity: firm, investor:, capital_commitment: commitment,
                                                         status: "Pending", folio_id: commitment.folio_id)
      remittance.save!(validate: false)
      remittance.update_columns(call_amount_cents: row[name].to_i * 100, collected_amount_cents: 0)
    end
  end
  @fund2 ||= fund
end

# ── Doing ──

When("Jarvis shows a comparison of {string} by {string} across {string} of {string}") do |call_ref, rows, across, value|
  jarvis_tool_call(jarvis_session_of(@user), "sh_#{call_ref}_#{SecureRandom.hex(3)}", "show_table", jarvis_pivot_args(call_ref, rows, across, value))
end

When("Jarvis shows a comparison of {string} with the pivot:") do |call_ref, json|
  args = { "call_ref" => call_ref, "pivot" => JSON.parse(json) }
  jarvis_tool_call(jarvis_session_of(@user), "sh_#{call_ref}_#{SecureRandom.hex(3)}", "show_table", args)
end

When("Meera runs the lookups {string} to {string} of {string}") do |first, last, tool|
  prefix = first[/\A\D+/]
  (first[/\d+\z/].to_i..last[/\d+\z/].to_i).each do |n|
    jarvis_tool_call(jarvis_session_of(@user), "#{prefix}#{n}", tool, {}, turn: 1)
    expect(@jarvis_status).to eq(200)
  end
end

# ── Checking ──

# The first row is the table's heading row, then each body row, then the Total row if there is one
Then("the comparison reads:") do |table|
  expect(@jarvis_json["screen_html"]).to be_present, @jarvis_json.inspect
  expect(jarvis_table_cells).to eq(table.raw)
end

Then("the comparison has {int} body rows") do |count|
  expect(jarvis_screen.css("tbody tr").size).to eq(count)
end

Then("the comparison has no Total row") do
  expect(jarvis_screen.css("tfoot")).to be_empty
end

Then("the comparison has no Change column") do
  expect(jarvis_screen.css("th").map(&:text)).not_to include("Change")
end

Then("the comparison shows the cell {string} in the row {string}") do |text, label|
  row = jarvis_screen.css("tbody tr").detect { |tr| tr.css("td").first.text.strip == label }
  expect(row).to be_present, jarvis_table_cells.inspect
  expect(row.css("td").map { |cell| cell.text.strip }).to include(text)
end

Then("the comparison columns are {string}") do |headings|
  expect(jarvis_screen.css("thead th").map { |th| th.text.strip }).to eq(headings.split(" | "))
end

Then("Meera's session keeps {int} lookups for the table") do |count|
  expect(JarvisLimits.redis.llen(JarvisResultCache.list_key(jarvis_session_of(@user)))).to eq(count)
end

Then("the lookup {string} is no longer kept for the table") do |call_ref|
  expect(JarvisResultCache.read(jarvis_session_of(@user), call_ref)).to be_nil
end

Then("the lookup {string} keeps {int} rows for the table and says it was cut") do |call_ref, rows|
  entry = JarvisResultCache.read(jarvis_session_of(@user), call_ref)
  expect([entry["rows"].size, entry["cut"]]).to eq([rows, true])
end

Then("the lookup {string} keeps {int} rows for the table") do |call_ref, rows|
  entry = JarvisResultCache.read(jarvis_session_of(@user), call_ref)
  expect(entry["rows"].size).to eq(rows)
end

Then("the lookup {string} keeps fewer than {int} rows within the size cap") do |call_ref, rows|
  key = JarvisResultCache.key(jarvis_session_of(@user), call_ref)
  entry = JarvisResultCache.read(jarvis_session_of(@user), call_ref)
  expect(entry["rows"].size).to be < rows
  expect(entry["cut"]).to be(true)
  expect(JarvisLimits.redis.get(key).bytesize).to be <= JarvisResultCache::MAX_ENTRY_BYTES
end

# Task 1.5
When("the Jarvis demo seed runs twice") do
  2.times { JarvisDemoSeed.new.seed }
end

Then("the demo firm has one {string} portfolio company with {int} quarterly Revenue figures") do |name, count|
  firm = Entity.find_by!(name: JarvisDemoSeed::FIRM)
  company = Investor.where(entity_id: firm.id, investor_name: name, category: "Portfolio Company")
  expect(company.count).to eq(1)
  expect(Kpi.where(entity_id: firm.id, portfolio_company_id: company.first.id, name: "Revenue").count).to eq(count)
end

Then("the demo firm has one investor {string}") do |name|
  firm = Entity.find_by!(name: JarvisDemoSeed::FIRM)
  expect(Investor.where(entity_id: firm.id, investor_name: name).count).to eq(1)
end

# ═══ Phase 2: charts and tiles ═══

module JarvisConsoleChartSteps
  def jarvis_chart_spec
    node = jarvis_screen.at_css("[data-chart-renderer-spec-value]")
    expect(node).to be_present, @jarvis_json.inspect
    JSON.parse(node["data-chart-renderer-spec-value"])
  end

  def jarvis_dataset(label)
    jarvis_chart_spec.dig("data", "datasets").detect { |set| set["label"] == label } or raise "no dataset #{label}: #{jarvis_chart_spec.dig('data', 'datasets').pluck('label')}"
  end
end

World(JarvisConsoleChartSteps)

# Roughly "Jarvis draws a "line" chart of "fc_k2" with x "as_of" and y "value" by "portfolio_company" in turn 3"
When(/^Jarvis draws a "([^"]*)" chart of "([^"]*)" with x "([^"]*)" and y "([^"]*)"(?: by "([^"]*)")?(?: in turn (\d+))?$/) do |kind, call_ref, x, y, series, turn|
  args = { "call_ref" => call_ref, "x" => x, "y" => y, "kind" => kind, "series" => series }.compact
  jarvis_tool_call(jarvis_session_of(@user), "ch_#{call_ref}_#{SecureRandom.hex(3)}", "show_chart", args, turn: (turn || 1).to_i)
end

# Part A: several y columns, e.g. Jarvis draws a "bar" chart of "fc_g1" with x "company" and y columns "realized, unrealized" by "fund"
When(/^Jarvis draws a "([^"]*)" chart of "([^"]*)" with x "([^"]*)" and y columns "([^"]*)"(?: by "([^"]*)")?$/) do |kind, call_ref, x, ys, series|
  args = { "call_ref" => call_ref, "x" => x, "y" => ys.split(", "), "kind" => kind, "series" => series }.compact
  jarvis_tool_call(jarvis_session_of(@user), "ch_#{call_ref}_#{SecureRandom.hex(3)}", "show_chart", args)
end

Then("the turn's snapshot holds a chart with {int} datasets") do |count|
  session = jarvis_session_of(@user)
  item = JarvisScreenSnapshot.pending(session, 1).detect { |i| i["kind"] == "chart" }
  expect(item).to be_present
  expect(item.dig("locals", "spec", "data", "datasets").size).to eq(count)
end

When("Jarvis shows tiles:") do |table|
  items = table.hashes.map do |row|
    item = { "label" => row["label"], "call_ref" => row["call_ref"], "pick" => row["pick"] }
    item["column"] = row["column"] if row["column"].present?
    item["match"] = { "column" => row["match_column"], "equals" => row["match_equals"] } if row["match_column"].present?
    item
  end
  jarvis_tool_call(jarvis_session_of(@user), "kp_#{SecureRandom.hex(3)}", "show_kpis", { "items" => items })
end

Then("the chart is a {string} chart with {int} datasets") do |type, count|
  spec = jarvis_chart_spec
  expect(spec["type"]).to eq(type)
  expect(spec.dig("data", "datasets").size).to eq(count)
end

Then("the chart labels are {string}") do |labels|
  expect(jarvis_chart_spec.dig("data", "labels")).to eq(labels.split(", "))
end

Then("the chart has {int} labels") do |count|
  expect(jarvis_chart_spec.dig("data", "labels").size).to eq(count)
end

Then("the chart dataset {string} has the data {string}") do |label, data|
  expected = data.split(", ").map { |value| value == "null" ? nil : value.to_f }
  expect(jarvis_dataset(label)["data"]).to eq(expected)
end

Then("the chart dataset names are {string}") do |names|
  expect(jarvis_chart_spec.dig("data", "datasets").pluck("label")).to eq(names.split(", "))
end

Then("the chart y axis is titled {string}") do |title|
  expect(jarvis_chart_spec.dig("options", "scales", "y", "title", "text")).to eq(title)
end

Then("the chart stacks both scales") do
  scales = jarvis_chart_spec.dig("options", "scales")
  expect([scales.dig("x", "stacked"), scales.dig("y", "stacked")]).to eq([true, true])
end

Then("the chart is drawn by the chart-renderer controller") do
  expect(jarvis_screen.css("[data-controller='chart-renderer'] canvas[data-chart-renderer-target='canvas']").size).to eq(1)
end

Then("the answer says the chart replaces the last one") do
  expect(@jarvis_json["replace_chart"]).to be(true)
end

Then("the answer says the chart is the first of its turn") do
  expect(@jarvis_json["replace_chart"]).to be(false)
end

Then("the answer is for the {string} slot") do |slot|
  expect(@jarvis_json["slot"]).to eq(slot)
end

Then("the tiles read:") do |table|
  tiles = jarvis_screen.css(".card").map { |card| [card.at_css("h2").text.strip, card.at_css(".card-subtitle").text.strip] }
  expect(tiles).to eq(table.raw.map { |row| [row[0], row[1]] })
end

Then("{int} tiles are drawn") do |count|
  expect(jarvis_screen.css("h2").size).to eq(count)
end

Then("no HTML element named {string} is in the screen") do |tag|
  expect(jarvis_screen.css(tag)).to be_empty
end

# Another user's session holding a lookup of its own (the result cache is per session)
Given("Arjun's session holds the lookup {string} of {string} with a Revenue row") do |call_ref, tool|
  rows = [jarvis_kpi_row("Saffron Foods", "31/03/2026", 42.0)]
  JarvisResultCache.write(@other_session, call_ref, { tool:, args: {}, columns: rows.first.keys, rows:, total: 1, fetched_at: Time.current.iso8601 })
end

# ═══ Phase 3: house rules, spoken money, the instruction ═══

module JarvisHouseRuleSteps
  def jarvis_admin(full_name, firm_name)
    @jarvis_users ||= {}
    first = full_name.split.first
    @jarvis_users[first] ||= jarvis_user(full_name, firm_name, roles: %w[company_admin])
  end

  def jarvis_open_house_rules_as(first)
    jarvis_sign_in_as(jarvis_user_named(first))
    visit(edit_jarvis_house_rules_path)
  end

  def jarvis_rule(firm = "Demo Capital") = JarvisHouseRule.find_by(entity_id: jarvis_firm(firm).id)

  # What the last Gemini token request locked in as the instruction (a reconnect's answer carries no instruction of its own)
  def jarvis_last_token_instruction
    JSON.parse(@jarvis_token_requests.last.body).dig("bidiGenerateContentSetup", "systemInstruction", "parts", 0, "text")
  end
end

World(JarvisHouseRuleSteps)

Given("Meera is only an employee") do
  jarvis_user_named("Meera").remove_role(:company_admin)
end

Given("{string} is a Jarvis firm admin at {string}") do |full_name, firm|
  jarvis_admin(full_name, firm)
end

Given("{string} is a Jarvis firm admin at {string} with Jarvis on") do |full_name, firm|
  jarvis_enable!(firm)
  jarvis_admin(full_name, firm)
end

# A record saved straight to the model, as an admin's save would leave it
Given("Demo Capital's house rules are saved with amount style {string}, decimals {int}, English {string} and the preferences:") do |style, decimals, english, table|
  JarvisHouseRule.create!(entity: jarvis_firm("Demo Capital"), amount_style: style, spoken_decimals: decimals, answer_in_english: english == "on",
                          preferences: table.raw.flatten)
end

Given("Demo Capital's house rules are saved with the single preference:") do |text|
  JarvisHouseRule.create!(entity: jarvis_firm("Demo Capital"), preferences: [text.chomp])
end

When("Arjun saves the house rules with amount style {string}, decimals {int}, English {string} and the preferences:") do |style, decimals, english, text|
  jarvis_open_house_rules_as("Arjun")
  choose(style)
  select(decimals.to_s, from: "Decimals when speaking")
  english == "on" ? check("Always answer in English") : uncheck("Always answer in English")
  fill_in("Preferences", with: text.chomp)
  click_button("Save")
end

When("Arjun saves the house rules with decimals {int}") do |decimals|
  jarvis_open_house_rules_as("Arjun")
  select(decimals.to_s, from: "Decimals when speaking")
  click_button("Save")
end

# Arjun changes only the amount style (a second saved version)
When("Arjun saves the house rules again with amount style {string}") do |style|
  jarvis_open_house_rules_as("Arjun")
  choose(style)
  click_button("Save")
end

When("Arjun saves {int} preferences and {int} blank lines") do |count, blanks|
  jarvis_open_house_rules_as("Arjun")
  lines = Array.new(count) { |i| "Preference #{i + 1}" } + Array.new(blanks, "")
  fill_in("Preferences", with: lines.shuffle(random: Random.new(1)).join("\n"))
  click_button("Save")
end

When("Arjun saves a preference of {int} characters") do |length|
  jarvis_open_house_rules_as("Arjun")
  fill_in("Preferences", with: "x" * length)
  click_button("Save")
end

# A crafted submit: the form's own select cannot send 3
When("Arjun submits the house rules with decimals {int} by hand") do |decimals|
  jarvis_sign_in_as(jarvis_user_named("Arjun"))
  visit(edit_jarvis_house_rules_path)
  page.driver.submit(:patch, jarvis_house_rules_path, jarvis_house_rule: { amount_style: "indian", spoken_decimals: decimals })
end

When("{word} opens the Jarvis house rules") do |first|
  jarvis_open_house_rules_as(first)
end

When("Meera submits Jarvis house rules by hand") do
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  page.driver.submit(:patch, jarvis_house_rules_path, jarvis_house_rule: { amount_style: "international", spoken_decimals: 2 })
end

When("Olga submits Jarvis house rules for Demo Capital by hand") do
  jarvis_sign_in_as(jarvis_user_named("Olga"))
  page.driver.submit(:patch, jarvis_house_rules_path,
                     jarvis_house_rule: { entity_id: jarvis_firm("Demo Capital").id, amount_style: "international", spoken_decimals: 2, preferences_text: "From Olga" })
end

When("Meera signs in again and starts Jarvis") do
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  jarvis_start!
end

When("Meera signs in again and reconnects Jarvis") do
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  jarvis_request(:post, "/jarvis_sessions/#{jarvis_session_of(@user).id}/reconnect")
end

Then("the house rules history shows {string} and {string}") do |first, second|
  within("div.card", text: "History") do
    expect(page).to have_content(first)
    expect(page).to have_content(second)
  end
end

Then("Demo Capital's house rules are version {int}") do |version|
  expect(jarvis_rule.version).to eq(version)
end

Then("Demo Capital has no house rules saved") do
  expect(JarvisHouseRule.where(entity_id: jarvis_firm("Demo Capital").id)).to be_none
end

Then("Demo Capital's house rules keep {int} preferences") do |count|
  expect(jarvis_rule.preferences.size).to eq(count)
end

Then("the Jarvis house rules menu entry is shown") do
  visit("/")
  find("#drop3").click
  expect(page).to have_css("#jarvis_house_rules_menu", visible: :all)
end

Then("the Jarvis house rules menu entry is not shown") do
  visit("/")
  expect(page).to have_no_css("#jarvis_house_rules_menu", visible: :all)
end

Then("the Jarvis house rules are refused") do
  expect(page).to have_content("Access Denied").or have_current_path(root_path)
  expect(page).to have_no_css("form[action='#{jarvis_house_rules_path}']")
end

Then("Other Capital's house rules prefer {string} and Demo Capital has none") do |preference|
  expect(jarvis_rule("Other Capital").preferences).to eq([preference])
  expect(jarvis_rule("Demo Capital")).to be_nil
end

Then("the session {int} of Meera started under house rules version {int}") do |position, version|
  sessions = JarvisSession.where(user_id: jarvis_user_named("Meera").id).order(:id)
  expect(sessions[position - 1].house_rules_version).to eq(version)
end

Then("Meera's session started under no house rules version") do
  expect(jarvis_session_of(@user).house_rules_version).to be_nil
end

Then("the instruction has the house rules block after the fixed rules") do
  text = @jarvis_json["system_instruction"]
  expect(text).to include("House rules of Demo Capital (version")
  expect(text.index("House rules of")).to be > text.index("Answer only from the lookup tools")
end

Then("the instruction has no house rules block") do
  expect(@jarvis_json["system_instruction"]).not_to include("House rules of")
end

Then("the instruction answer has the line {string}") do |line|
  expect(@jarvis_json["system_instruction"].lines.map(&:chomp)).to include(line)
end

Then("the reconnect instruction does not include {string}") do |text|
  expect(jarvis_last_token_instruction).not_to include(text)
end

Then("the reconnect instruction includes {string}") do |text|
  expect(jarvis_last_token_instruction).to include(text)
end

Then("the instruction answer ends with the house rules block of {int} lines") do |count|
  block = @jarvis_json["system_instruction"].split("House rules of").last.lines.drop(1).map(&:chomp).compact_blank
  expect(block.size).to eq(count)
  expect(block.all? { |line| line.start_with?("- ") }).to be(true), block.inspect
end

# Spoken money ---------------------------------------------------------------------------------------------------------

Given("Demo Capital has the house rules with amount style {string} and decimals {int}") do |style, decimals|
  JarvisHouseRule.create!(entity: jarvis_firm("Demo Capital"), amount_style: style, spoken_decimals: decimals)
end

Then("the lookup answer for the model has {string} equal to {string}") do |path, expected|
  value = path.split(".").inject(jarvis_for_model) { |node, key| node.is_a?(Array) ? node[key.to_i] : node[key] }
  expect(value).to eq(expected)
end

Then("the lookup answer for the model has no {string} keys in its rows") do |suffix|
  expect(jarvis_for_model["data"].flat_map(&:keys).grep(/#{Regexp.escape(suffix)}\z/)).to be_empty
end

Then("the spoken total of {string} is {string}") do |column, words|
  expect(jarvis_for_model.dig("summary", "totals", column, "spoken")).to eq(words)
end

Then("the written total of {string} is {string}") do |column, text|
  expect(jarvis_for_model.dig("summary", "totals", column, "value")).to eq(text)
end

Then("the row of {string} says {string} as {string}") do |investor, field, words|
  row = jarvis_for_model["data"].detect { |r| r["investor"] == investor }
  expect(row[field]).to eq(words)
end

# The KPI tool stands in for "a lookup that returns money in some currency" without building a fund for it
Given("the KPI tool will answer a dollar amount of {string}") do |amount|
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return([{ investor: "Acme", committed: amount }])
end

Given("the KPI tool will answer rupee amounts of {string} and {string}") do |first, second|
  allow_any_instance_of(PortfolioAssistantDataManager).to receive(:list_portfolio_kpis).and_return([{ investor: "Small", committed: first }, { investor: "Tiny", committed: second }])
end

Then("the answer carries the tools {string}") do |names|
  expect(@jarvis_json["tools"].pluck("name")).to include(*names.split(", "))
end

# Support's "Login as" lives in the browser session, so these two do not sign in again (jarvis_open_house_rules_as would drop it)
When("Meera visits the Jarvis house rules without signing in again") do
  page.driver.header("Accept", "text/html")
  visit(edit_jarvis_house_rules_path)
end

When("Meera submits Jarvis house rules by hand without signing in again") do
  page.driver.header("Accept", "text/html")
  page.driver.submit(:patch, jarvis_house_rules_path, jarvis_house_rule: { amount_style: "international", spoken_decimals: 2 })
end

# ═══ Phase 4: name resolution and the briefing ═══

module JarvisPhase4Steps
  def jarvis_fill_investors(total)
    firm = jarvis_firm("Demo Capital")
    existing = Investor.where(entity_id: firm.id).count
    template = Investor.where(entity_id: firm.id).first
    now = Time.current
    rows = Array.new(total - existing) do |i|
      template.attributes.except("id").merge("investor_name" => "Filler #{i} Holdings", "created_at" => now, "updated_at" => now, "pan" => nil, "investor_entity_id" => template.investor_entity_id)
    end
    rows.each_slice(2000) { |slice| Investor.insert_all(slice) }
  end

  def jarvis_named_investor(name, firm_name = "Demo Capital", category: nil)
    firm = jarvis_firm(firm_name)
    attrs = { entity: firm, investor_name: name, investor_entity: FactoryBot.create(:entity, entity_type: category ? "Company" : "Investor", name: "#{name} Entity") }
    attrs[:category] = category if category
    FactoryBot.create(:investor, **attrs)
  end

  def jarvis_at(created_at, record)
    record.update_columns(created_at:, updated_at: created_at)
    record
  end

  def jarvis_time(text) = Time.zone.strptime(text, "%d/%m/%Y %H:%M")

  def jarvis_payment(fund, call, name, amount, date, _firm_name = "Demo Capital")
    remittance = jarvis_remittance(fund, call, name, amount)
    payment = CapitalRemittancePayment.new(fund:, capital_remittance: remittance, entity: fund.entity, amount_cents: amount * 100, payment_date: date)
    payment.save!(validate: false)
    payment
  end

  def jarvis_names_of(list) = list.pluck("name")

  def jarvis_resolved = jarvis_for_model["data"]
end

World(JarvisPhase4Steps)

Given("Demo Capital has the investors:") do |table|
  table.raw.flatten.each { |name| jarvis_named_investor(name) }
end

Given("{string} has the investor {string}") do |firm, name|
  jarvis_enable!(firm)
  jarvis_named_investor(name, firm)
end

Given("Demo Capital has the portfolio companies {string} and {string}") do |first, second|
  [first, second].each { |name| jarvis_named_investor(name, category: "Portfolio Company") }
end

Given("Demo Capital has the funds {string} and {string}") do |first, second|
  @fund2 = jarvis_fund(first)
  @fund3 = jarvis_fund(second)
end

Given("Meera may only see {string} of Demo Capital's funds") do |name|
  jarvis_user_named("Meera").remove_role(:company_admin)
  AccessRight.create!(entity: jarvis_firm("Demo Capital"), owner: jarvis_fund(name), user_id: jarvis_user_named("Meera").id, notify: false, permissions: [:read])
end

Given("Demo Capital has {int} more investors surnamed {string}") do |count, surname|
  count.times { |i| jarvis_named_investor("#{%w[Asha Bina Chitra Disha Esha Fiza Gauri][i % 7]} #{surname}") }
end

When("Meera asks {string} for the name {string} as {string}") do |tool, name, call_ref|
  jarvis_tool_call(jarvis_session_of(@user), call_ref, tool, { "name" => name })
end

When("Meera asks {string} for a name of {int} characters as {string}") do |tool, length, call_ref|
  jarvis_tool_call(jarvis_session_of(@user), call_ref, tool, { "name" => "A" * length })
end

Then("the name resolves to {string} with the names {string}") do |status, names|
  expect(jarvis_resolved["status"]).to eq(status)
  expect(jarvis_resolved["matches"].pluck("name")).to eq(names.split(", ").compact_blank)
end

Then("the nearest names are {string}") do |names|
  expect(jarvis_resolved["nearest"].pluck("name")).to eq(names.split(", ").compact_blank)
end

Then("the answer names no {string}") do |text|
  expect(@jarvis_json.to_json).not_to include(text)
end

Then("the lookup {string} is of the tool {string} with the outcome {string}") do |call_ref, tool, outcome|
  lookup = JarvisLookup.find_by!(call_ref:)
  expect([lookup.tool_name, lookup.outcome]).to eq([tool, outcome])
end

Then("Meera's session has counted {int} lookups") do |count|
  expect(jarvis_session_of(@user).reload.lookups_count).to eq(count)
end

Then("the answer holds {int} matches best first") do |count|
  scores = jarvis_resolved["matches"].pluck("score")
  expect(scores.size).to eq(count)
  expect(scores).to eq(scores.sort.reverse)
end

Then("the same question costs the same number of queries with {int} investors as with the few") do |total|
  session = jarvis_session_of(@user)
  few = jarvis_count_queries { jarvis_tool_call(session, "big0", "resolve_investor", { "name" => "Bhavna Shah" }) }
  jarvis_fill_investors(total)
  many = jarvis_count_queries { jarvis_tool_call(session, "big1", "resolve_investor", { "name" => "Bhavna Shah" }) }
  expect(jarvis_resolved["status"]).to eq("one")
  expect(jarvis_resolved["matches"].pluck("name")).to eq(["Bhavna Shah"])
  expect(many).to eq(few)
end

# ── Briefing ──

Given("the clock reads {string}") do |text|
  travel_to(jarvis_time(text))
end

Given("Meera had a Jarvis session at {string}") do |text|
  # Started now and dated back: moving the clock would age the browser's sign-in past its timeout
  jarvis_start!
  jarvis_session_of(@user).update_columns(created_at: jarvis_time(text), status: "ended")
end

Given("Demo Capital reports in rupees") do
  jarvis_firm("Demo Capital").update_columns(currency: "INR")
end

Given("Meera starts Jarvis now") do
  jarvis_start!
end

Given("the briefing records of Demo Capital") do
  @fund2 ||= jarvis_fund("Fund II")
  c6 = jarvis_at(jarvis_time("17/12/2026 08:00"), jarvis_call(@fund2, "Call 6"))
  c7 = jarvis_at(jarvis_time("18/12/2026 08:00"), jarvis_call(@fund2, "Call 7"))
  jarvis_payment(@fund2, c6, "Kotak Family Office", 12_000_000, Date.new(2026, 12, 17))
  jarvis_payment(@fund2, c7, "Nair Trust", 11_000_000, Date.new(2026, 12, 18))
  jarvis_payment(@fund2, c7, "Arora Holdings", 8_000_000, Date.new(2026, 12, 18))
  jarvis_payment(@fund2, c6, "Old Payer", 5_000_000, Date.new(2026, 12, 16))
  firm = jarvis_firm("Demo Capital")
  ["Nair Trust", "Bhavna Shah", "Anil Kulkarni", "Iyer Ventures"].each do |name|
    investor = Investor.find_by(entity_id: firm.id, investor_name: name) || jarvis_named_investor(name)
    kyc = FactoryBot.build(:investor_kyc, entity: firm, investor:, full_name: name)
    kyc.save!(validate: false)
    kyc.update_columns(updated_at: jarvis_time("18/12/2026 06:00"), created_at: jarvis_time("01/11/2026 06:00"))
  end
  jarvis_documents(firm, 9)
end

# E182 — a second fund that keeps its books in dollars, with one payment inside the window
Given("Fund II is in rupees and a dollar fund has a payment of {int} dated {string}") do |amount, date|
  @fund2 ||= jarvis_fund("Fund II")
  @fund2.update_columns(currency: "INR")
  usd = jarvis_fund("Fund Dollar")
  usd.update_columns(currency: "USD")
  call = jarvis_at(jarvis_time("18/12/2026 08:00"), jarvis_call(usd, "Dollar Call"))
  jarvis_payment(usd, call, "Hudson Partners", amount, jarvis_time(date).to_date)
end

Then("the briefing total for payments received says {string} spoken as {string}") do |total, spoken|
  entry = jarvis_for_model["data"]["kinds"].detect { |k| k["kind"] == "payments received" }
  expect([entry["total"], entry["total_spoken"]]).to eq([total, spoken])
end

# One grouped query for every currency; the rest is the Pundit scope's own lookup of the user's funds
Then("the payments total costs one query") do
  briefing = JarvisBriefing.new(jarvis_user_named("Meera"), nil, nil)
  grouped = 0
  sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| grouped += 1 if payload[:sql].to_s.match?(/GROUP BY\s+["`]?funds["`]?\.["`]?currency/i) }
  total = jarvis_count_queries { briefing.send(:payments) }
  ActiveSupport::Notifications.unsubscribe(sub)
  expect([grouped, total <= 3]).to eq([1, true])
end

Given("Demo Capital has {int} documents added today") do |count|
  jarvis_documents(jarvis_firm("Demo Capital"), count)
end

Given("Demo Capital's records are all older than {int} days") do |days|
  stamp = Time.current - days.days
  [CapitalCall, CapitalRemittancePayment, InvestorKyc, Document].each { |model| model.update_all(created_at: stamp, updated_at: stamp, **(model == CapitalRemittancePayment ? { payment_date: stamp.to_date } : {})) }
end

Given("Fund III has a capital call created on {string}") do |text|
  jarvis_at(jarvis_time(text), jarvis_call(@fund3, "Hidden Call"))
end

Given("Other Capital has a capital call created on {string}") do |text|
  jarvis_enable!("Other Capital")
  fund = jarvis_fund("Fund A", "Other Capital")
  jarvis_at(jarvis_time(text), jarvis_call(fund, "Zephyr Call"))
end

When("Meera asks what changed") do
  jarvis_tool_call(jarvis_session_of(@user), "wc1", "what_changed", {})
end

When("Meera asks what changed since {string}") do |text|
  jarvis_tool_call(jarvis_session_of(@user), "wc1", "what_changed", { "since" => text })
end

When("Meera asks what changed since {int} days ago") do |days|
  jarvis_tool_call(jarvis_session_of(@user), "wc1", "what_changed", { "since" => (Time.zone.today - days).iso8601 })
end

Then("the briefing starts {string}") do |text|
  expect(jarvis_for_model.to_json.downcase).to include("since #{text}").or include("\"since\":\"#{text}\"")
end

Then("the briefing counts {int} for {string}") do |count, kind|
  # "Nothing new since …" is the whole answer when every count is zero
  entry = jarvis_for_model.is_a?(Hash) ? jarvis_for_model["data"]["kinds"].detect { |k| k["kind"] == kind } : { "count" => 0 }
  expect(entry["count"]).to eq(count)
end

Then("the briefing names {string} for {string}") do |names, kind|
  entry = jarvis_for_model["data"]["kinds"].detect { |k| k["kind"] == kind }
  expect(entry["names"]).to eq(names.split(", ").compact_blank)
end

Then("the briefing total for payments received is {string}") do |text|
  entry = jarvis_for_model["data"]["kinds"].detect { |k| k["kind"] == "payments received" }
  expect(entry["total"]).to eq(text)
end

Then("the briefing words say {string}") do |text|
  expect(jarvis_for_model.to_s).to include(text)
end

Then("the briefing is cached as {int} rows") do |count|
  expect(JarvisResultCache.read(jarvis_session_of(@user), "wc1")["rows"].size).to eq(count)
end

Then("the briefing costs the same number of queries with {int} documents as with {int}") do |more, few|
  session = jarvis_session_of(@user)
  first = jarvis_count_queries { jarvis_tool_call(session, "q1", "what_changed", {}) }
  jarvis_documents(jarvis_firm("Demo Capital"), more - few)
  second = jarvis_count_queries { jarvis_tool_call(session, "q2", "what_changed", {}) }
  expect(second).to eq(first)
  # Two for each of the seven kinds (investments, valuations and KPI reports since Dec 21, 2026), and the user's own access
  expect(jarvis_count_queries { JarvisBriefing.call(user: jarvis_user_named("Meera")) }).to be <= 16
end

Then("the briefing says it was limited to {string}") do |text|
  expect(jarvis_for_model.to_json).to include("limited to #{text}")
end

def jarvis_documents(firm, count)
  folder = Folder.where(entity_id: firm.id).first || FactoryBot.build(:folder, entity: firm, name: "Docs #{SecureRandom.hex(3)}").tap { |f| f.save!(validate: false) }
  count.times do |i|
    doc = FactoryBot.build(:document, entity: firm, folder:, user: User.find_by(entity_id: firm.id), name: "Doc #{format('%02d', i)} #{SecureRandom.hex(2)}")
    doc.save!(validate: false)
    doc.update_columns(created_at: Time.current - i.minutes)
  end
end

# E183 — a soft-deleted row (Trackable is paranoid) still holds the unique entity_id
Given("Demo Capital's house rules were saved and then deleted") do
  firm = Entity.find_by!(name: "Demo Capital")
  JarvisHouseRule.create!(JarvisHouseRule::DEFAULTS.merge(entity: firm, preferences: ["Old rule"])).destroy
  expect(JarvisHouseRule.only_deleted.where(entity_id: firm.id).count).to eq(1)
end

Then("Demo Capital has one house rules row, not deleted") do
  firm = Entity.find_by!(name: "Demo Capital")
  rows = JarvisHouseRule.with_deleted.where(entity_id: firm.id)
  expect(rows.count).to eq(1)
  expect(rows.first.deleted_at).to be_nil
end

# H122, X133 — the deep-answer model on the house rules page (owner, 2026-12-19): the firm's pin on its settings
Given("Demo Capital has a Gemini key and an Anthropic key") do
  jarvis_setting("Demo Capital").update!(gemini_api_key: "test-gemini-key-123", anthropic_api_key: "test-anthropic-key", openai_api_key: nil)
end

When("Arjun opens the house rules") { jarvis_open_house_rules_as("Arjun") }

Then("the deep answer model reads {string}") do |label|
  expect(page).to have_select("Model for deep answers", selected: label)
end

When("Arjun picks the deep answer model {string} and saves") do |label|
  jarvis_open_house_rules_as("Arjun")
  select(label, from: "Model for deep answers")
  click_button("Save")
end

# A crafted post: the form never offers a model the firm has no key for
When("Arjun posts the house rules with decimals {int} and the deep answer model {string}") do |decimals, model|
  jarvis_open_house_rules_as("Arjun")
  page.driver.submit(:patch, jarvis_house_rules_path,
                     { jarvis_house_rule: { amount_style: "by_currency", spoken_decimals: decimals, deep_model: model } })
end

Then("Demo Capital's deep answer model is {string}") do |model|
  expect(jarvis_setting("Demo Capital").reload.jarvis_slow_brain_model).to eq(model)
end

Then("Demo Capital's deep answer model is the default") do
  expect(jarvis_setting("Demo Capital").reload.jarvis_slow_brain_model).to be_nil
end

Then("Demo Capital's house rules have not been saved") do
  expect(jarvis_rule).to be_nil
end

# X106 / E434 — one chart per currency in the same card (JarvisAnswerChart#build_by_currency)
When(/^Jarvis draws a "([^"]*)" chart of "([^"]*)" with x "([^"]*)" and y "([^"]*)" in "([A-Z]{3})"$/) do |kind, call_ref, x, y, currency|
  args = { "call_ref" => call_ref, "x" => x, "y" => y, "kind" => kind, "currency" => currency }
  jarvis_tool_call(jarvis_session_of(@user), "ch_#{call_ref}_#{SecureRandom.hex(3)}", "show_chart", args)
end

Then(/^the card holds (\d+) charts?: (.+)$/) do |count, list|
  nodes = jarvis_screen.css("[data-chart-renderer-spec-value]")
  expect(nodes.size).to eq(count.to_i), @jarvis_json.inspect
  headings = [jarvis_screen.at_css(".card-header .fw-semibold").text.squish] + jarvis_screen.css(".card-body p.fw-semibold").map { |node| node.text.squish }
  list.scan(/"([^"]+)" labelled "([^"]+)"/).each_with_index do |(code, labels), index|
    expect(headings[index]).to end_with(code)
    expect(JSON.parse(nodes[index]["data-chart-renderer-spec-value"]).dig("data", "labels")).to eq(labels.split(", "))
  end
end
