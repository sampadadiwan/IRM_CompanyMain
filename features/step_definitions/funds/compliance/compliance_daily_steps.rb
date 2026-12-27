# Room left, failing names and Needs you — openspec/changes/compliance-trust-and-daily-use/business-rules.md (groups 4–6).
module ComplianceDailyWorld
  # The row of a name in the item's Who fails table
  def cmp_failing_row(name)
    find("#failing_names_table tbody tr", text: name)
  end

  def cmp_needs_you_badges
    all("#needs_you_rows > li .badge").map { |b| b.text.strip }
  end
end
World(ComplianceDailyWorld)

# ── Room left ───────────────────────────────────────────────────────────────────────────────
When('I open the compliance checks of {string}') do |fund_name|
  visit fund_compliance_pack_path(cmp_fund_pack(fund_name))
  # The pack's checks load into their own frame
  expect(page).to have_css("table[id^='results_'] tbody tr", wait: 10)
end

Then('the check {string} has the room {string}') do |check, room|
  expect(page).to have_css("#result_#{cmp_check_key(check)} .room-left", text: room)
end

Then('the check {string} is marked {string}') do |check, badge|
  expect(page).to have_css("#result_#{cmp_check_key(check)} .badge", text: badge)
end

Then('the check {string} has no room because {string}') do |check, why|
  cell = find("#result_#{cmp_check_key(check)} .room-left")
  expect(cell.text).to eq("—")
  expect(cell.find("i")["aria-label"]).to include(why)
end

Then('the first checks listed are {string}') do |checks|
  keys = checks.split(", ").map { |check| "result_#{cmp_check_key(check)}" }
  expect(all("table[id^='results_'] tbody tr").first(keys.size).pluck(:id)).to eq(keys)
end

Then("the fund's card {string} reads {int}") do |label, count|
  expect(page).to have_css("#fund_compliance_stats .card", text: /#{count}\s*#{Regexp.escape(label)}/)
end

Then('the funds grid says {string} for {string}') do |text, fund_name|
  expect(page).to have_css("#fund_#{cmp_fund(fund_name).id}", text:)
end

Then(/^the room left of "([^"]*)"(?: on "([^"]*)")? is "([^"]*)", (close|not close)$/) do |check, fund_name, text, close|
  result = cmp_latest(fund_name || "Horizon Growth Fund I", cmp_check_key(check))
  room = ComplianceRoom.new(result, result.compliance_pack_version.check(result.check_key))
  expect(result.outcome).to eq("pass")
  expect(room.text).to eq(text)
  expect(room.close?).to be(close == "close")
end

# A fixed limit in USD, which an INR fund's figure is converted into
Given('the IFSCA pack also asks for a corpus of at least USD {int}') do |amount|
  version = cmp[:ifsca]
  definition = version.definition_hash
  definition["checks"] << { "key" => "ifsca_min_corpus", "name" => "Minimum corpus", "description" => "The scheme must raise at least this much.", "kind" => "limit",
                            "applies_to" => "all", "figure" => "corpus", "compare" => "gte", "limit" => { "value" => amount, "unit" => "amount", "currency" => "USD" },
                            "tested" => "continuous", "override" => "any", "time_to_fix_days" => 30, "severity" => "breach" }
  version.update_column(:definition, definition)
end

# A limit of zero that holds: nobody may commit more than ₹1,000 cr
Given('the fund agreement allows no investors at all in {string}') do |_fund_name|
  version = cmp[:fa].latest_published_version
  definition = version.definition_hash
  definition["measures"] << { "key" => "giants", "label" => "Investors above ₹1,000 cr", "unit" => "count", "op" => "count_distinct", "source" => "commitments",
                              "field" => "investor", "filters" => [["amount", "gt", 10_000_000_000]] }
  definition["checks"] << { "key" => "fa_count", "name" => "No investor above ₹1,000 cr", "description" => "Nobody may commit more than ₹1,000 cr.", "kind" => "limit",
                            "applies_to" => "all", "figure" => "giants", "compare" => "lte", "limit" => { "value" => 0, "unit" => "count" }, "tested" => "continuous",
                            "override" => "any", "time_to_fix_days" => 30, "severity" => "breach" }
  version.update_column(:definition, definition)
end

# ── Failing names ───────────────────────────────────────────────────────────────────────────
Then('who fails lists {string} off by {string} with the button {string}') do |name, short, button|
  row = cmp_failing_row(name)
  expect(row).to have_text(short)
  expect(row).to have_link(button)
end

Then('who fails lists {string} with the problem {string} and the button {string}') do |name, problem, button|
  row = cmp_failing_row(name)
  expect(row).to have_text(problem)
  expect(row).to have_link(button)
end

Then('who fails lists {string} as {string}') do |name, text|
  row = cmp_failing_row(name)
  expect(row).to have_text(text)
  expect(row).to have_no_css("a")
end

Then('who fails is, in order, {string}') do |list|
  rows = all("#failing_names_table tbody tr").map { |r| "#{r.find('td:first-child').text}: #{r.find('.badge').text.strip}" }
  expect(rows).to eq(list.split("; "))
end

Then('who fails shows {int} names') do |count|
  expect(page).to have_css("#failing_names_table tbody tr", count:, visible: :visible)
end

When('I press the fix button of {string}') do |name|
  cmp_failing_row(name).find("a").click
end

Then('the commitments page shows only {string}') do |name|
  expect(page).to have_current_path(/capital_commitments/)
  commitment = CapitalCommitment.find_by!(investor_id: cmp_investor!(horizon, name).id)
  expect(page).to have_text("Showing 1 of 1", wait: 10)
  expect(page).to have_css("a[href*='/capital_commitments/#{commitment.id}']")
end

Given('the stored result of {string} has no names, as before this change') do |check|
  result = cmp_item(check).last_result
  result.update_column(:working, result.working_hash.except("failures", "failing_count"))
end

Then('the item has no Who fails list') do
  expect(page).to have_css("#item_working")
  expect(page).to have_no_css("#failing_names")
end

Given('the investor {string} is renamed {string}') do |name, new_name|
  cmp_investor!(horizon, name).update_columns(investor_name: new_name)
end

# ── Needs you ───────────────────────────────────────────────────────────────────────────────
Given('{string} is with {string}') do |check, name|
  cmp_item(check).update!(assignee: cmp_user(name), status: "in_progress")
end

Given('the compliance day is {string}') do |date|
  travel_back
  travel_to(ActiveSupport::TimeZone[ComplianceWorld::IST].parse("#{date} 10:00"))
end

Given('{string} carries a pack that cannot run') do |fund_name|
  cmp_attach!(cmp_fund(fund_name), cmp[:sebi].compliance_pack, "Category II")
  cmp_run!(fund_name, Time.zone.today.iso8601)
end

Given('a document of {string} has facts to confirm') do |_fund_name|
  cmp_doc!(cmp[:investments].fetch("Acme Foods"))
  doc = Document.where(owner_type: "PortfolioInvestment", owner_id: cmp[:investments].fetch("Acme Foods").id).order(:id).last
  reading = DocumentReading.create!(entity_id: horizon.id, document: doc, input_key: "ic_note", status: "read", file_checksum: "test", facts_signature: "test")
  reading.document_facts.create!(entity_id: horizon.id, fact_key: "amount", value_type: "text", source: "ai", status: "ai_read", value: "72")
end

Given('{string} has {int} more duties due on {string}') do |name, count, date|
  fund_pack = cmp_fund_pack("Horizon Growth Fund I")
  # Only these: the pack's own scheduled duties are left out of the count
  ComplianceDuty.where(fund_compliance_pack_id: fund_pack.id).delete_all
  key = fund_pack.compliance_pack_version.duties.first["key"]
  count.times do |i|
    ComplianceDuty.create!(entity_id: horizon.id, fund_compliance_pack: fund_pack, duty_key: key, period_key: "P#{i + 1}", due_on: cmp_date(date), owner: cmp_user(name))
  end
end

Then('Needs you lists, in order, {string}') do |badges|
  # Say what the page did show, so an error page or an empty list is told apart
  expect(page.has_css?("#needs_you_rows")).to be(true), page.text
  expect(page).to have_css("#needs_you_rows > li", count: badges.split("; ").size)
  expect(cmp_needs_you_badges).to eq(badges.split("; "))
end

Then('Needs you says {string}') do |text|
  expect(page).to have_css("#needs_you_rows", text:)
end

Then('Needs you does not say {string}') do |text|
  expect(page).to have_css("#needs_you")
  expect(page).to have_no_css("#needs_you", text:)
end

Then('Needs you shows {int} rows') do |count|
  expect(page).to have_css("#needs_you_rows > li", count:)
end

Then('every Needs you row has one button') do
  expect(all("#needs_you_rows > li").map { |li| li.all("a.btn").size }.uniq).to eq([1])
end

Then('Needs you offers to see all {string}') do |list|
  expect(all("#needs_you_more a").map { |a| a.text.squish }).to eq(list.split(", "))
end

Then('Getting started comes before Needs you') do
  expect(page).to have_css("#getting_started ~ #needs_you")
end
