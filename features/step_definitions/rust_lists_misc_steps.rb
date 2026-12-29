# Steps of features/rust_lists for the compliance, secondaries, opportunities, approvals, notices and events lists.
# Reuses rust_list_steps.rb (rows, buttons, filter, "from the app being tested"), grid_columns_inline_settings_steps.rb (the columns panel, "I open
# the … page", the plain employee) and ComplianceWorld (compliance_world.rb: packs, attachments, documents).

module RustListsMiscSteps
  # The other firm: whatever belongs to it must never show in my lists
  def rlm_other_firm
    @rlm_other_firm ||= FactoryBot.create(:entity, entity_type: @entity.entity_type, name: "Outsider Capital")
  end

  def rlm_firm(whose) = whose == "another" ? rlm_other_firm : @entity

  # An investor of the firm with a user of its own, made once per name
  def rlm_investor(name, entity = @entity)
    @rlm_investors ||= {}
    @rlm_investors[[entity.id, name]] ||= begin
      own_entity = FactoryBot.create(:entity, entity_type: "Investor", name:)
      FactoryBot.create(:user, entity: own_entity)
      FactoryBot.create(:investor, entity:, investor_entity: own_entity, investor_name: name)
    end
  end

  def rlm_investor_user(investor) = User.find_by!(entity_id: investor.investor_entity_id)

  # The records an employee can be given access to, by the word a feature uses
  def rlm_record(kind, name)
    case kind
    when "sale" then SecondarySale.find_by!(entity: @entity, name:)
    when "opportunity" then InvestmentOpportunity.find_by!(entity: @entity, company_name: name)
    when "approval" then Approval.find_by!(entity: @entity, title: name)
    else raise "No record of the kind #{kind}"
    end
  end

  # A published pack of the firm, or of CapHive (entity nil)
  def rlm_pack(entity, name, regime: "Fund agreement", publish: true)
    pack = CompliancePack.create!(entity_id: entity&.id, name:, regime:, locked: entity.nil?)
    # A CapHive pack is published only when each of its checks names its source and counsel has reviewed it
    definition = cmp_fa_definition
    (definition["checks"] + definition["duties"]).each { |rule| rule["citation"] ||= "LPA cl. 1.1" }
    version = pack.versions.create!(version_no: 1, definition:)
    return pack unless publish

    version.mark_tested!(nil)
    version.publish!(user: nil, attrs: { effective_from: Date.new(2026, 4, 1), applicability: "all", counsel_reviewer: "A. Kapoor", counsel_reviewed_on: Date.new(2026, 3, 20) }) || raise(version.errors.full_messages.to_sentence)
    pack
  end

  # The fund's attachment to the firm's pack
  def rlm_attachment(fund_name)
    FundCompliancePack.find_by!(fund_id: Fund.find_by!(name: fund_name).id)
  end

  def rlm_register_item(fund_name, attrs)
    attachment = rlm_attachment(fund_name)
    closed = attrs[:status] == "closed"
    ComplianceRegisterItem.create!(entity_id: attachment.entity_id, fund_id: attachment.fund_id, fund_compliance_pack: attachment,
                                   fix_by: 10.days.from_now.to_date, open_key: closed ? nil : "1", closed_on: (Time.zone.today if closed),
                                   closed_reason: ("cleared" if closed), **attrs)
  end

  # The page's own badge says which app drew it (as in rust_list_steps.rb, for pages without a table)
  def rlm_drawn_by = page.has_css?("#rendered-by-rust", visible: :all, wait: 0) ? "Rust" : "Rails"

  # A cell whose heading is given, of the row that holds the text
  def rlm_cell(table_id, row_text, heading)
    position = all("table##{table_id} thead th").map { |th| gcs_heading_text(th) }.index(heading)
    raise Capybara::ExpectationNotMet, "no heading #{heading}" unless position

    find("table##{table_id} tbody tr", text: row_text).all("td")[position].text.squish
  end
end
World(RustListsMiscSteps)

# --- Who drew the page, for pages without a table -----------------------------------------------------------------

Then("the screen with {string} should come from the app being tested") do |text|
  expect(page).to have_text(text, wait: 20)
  expect(rlm_drawn_by).to eq(RustBackend.enabled? ? "Rust" : "Rails")
end

Then("the screen with {string} should come from Rails") do |text|
  expect(page).to have_text(text, wait: 20)
  expect(rlm_drawn_by).to eq("Rails")
end

# --- Any list -------------------------------------------------------------------------------------------------------

# permissions: read, create, update, … as on the record's Access Rights
Given("my firm opened the {word} {string} to me with the permissions {string}") do |kind, name, permissions|
  AccessRight.create!(entity: @entity, owner: rlm_record(kind, name), user_id: @user.id, notify: false, permissions: rl_list(permissions).map(&:to_sym))
end

Then("in the {string} list the row {string} should have {string} under {string}") do |table_id, row_text, value, heading|
  gcs_eventually { rlm_cell(table_id, row_text, heading) == value }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "the cell was #{rlm_cell(table_id, row_text, heading).inspect}"
end

# The row's drop-down: opened as a user does, then read
Then("the row menu of {string} in the {string} list should offer {string}") do |row_text, table_id, labels|
  menu = find("table##{table_id} tbody tr", text: row_text).find(".dropdown")
  menu.find(".dropdown-toggle").click
  expect(menu).to have_css(".dropdown-menu.show")
  # The label only: some menus say under it what the item does
  expect(menu.all(".dropdown-menu a, .dropdown-menu button").map { |item| item.text.lines.first.squish }).to eq(rl_list(labels))
  # Closed again, so it covers nothing of the next step
  menu.find(".dropdown-toggle").click
end

# --- Compliance -----------------------------------------------------------------------------------------------------

Given("{word} firm monitors the funds {string} with the pack {string}") do |whose, fund_names, pack_name|
  firm = rlm_firm(whose)
  # Compliance is bought per firm
  firm.permissions.set(:enable_compliance)
  firm.save!
  pack = rlm_pack(firm, pack_name)
  rl_list(fund_names).each { |name| cmp_attach!(FactoryBot.create(:fund, entity: firm, name:), pack, "All funds") }
end

# Checks of the pack: fa_single_sector "Single-sector limit", fa_concentration "Fund agreement concentration", fa_ic_note "IC note for every investment"
Given("the compliance register holds:") do |table|
  table.hashes.each do |row|
    rlm_register_item(row["fund"], check_key: row["check"], status: row["status"], opened_on: row["opened days ago"].to_i.days.ago.to_date)
  end
end

Given("the compliance register holds {int} closed items of the fund {string}") do |count, fund_name|
  count.times { |i| rlm_register_item(fund_name, check_key: "fa_ic_note", status: "closed", opened_on: (i + 1).days.ago.to_date) }
end

When("I switch the register to {string}") do |label|
  find("#register_tabs .nav-link", text: label).click
end

Given("these compliance duties are due:") do |table|
  table.hashes.each do |row|
    attachment = rlm_attachment(row["fund"])
    done = row["done"] == "yes"
    ComplianceDuty.create!(entity_id: attachment.entity_id, fund_compliance_pack: attachment, duty_key: row["duty"], period_key: row["period"],
                           due_on: row["due in days"].to_i.days.from_now.to_date, done_on: (Time.zone.today if done), done_by: (@user if done))
  end
end

Given("the fund {string} has {int} more compliance duties") do |fund_name, count|
  attachment = rlm_attachment(fund_name)
  count.times do |i|
    ComplianceDuty.create!(entity_id: attachment.entity_id, fund_compliance_pack: attachment, duty_key: "extra_filing", period_key: "P#{i + 1}",
                           due_on: (60 + i).days.from_now.to_date)
  end
end

Given("{word} firm has the compliance pack {string} of the regime {string}") do |whose, name, regime|
  rlm_pack(rlm_firm(whose), name, regime:)
end

Given("CapHive has the published pack {string} and the draft pack {string}") do |published, draft|
  rlm_pack(nil, published, regime: "SEBI")
  rlm_pack(nil, draft, regime: "SEBI", publish: false)
end

Given("my firm has {int} draft compliance packs") do |count|
  count.times { |i| CompliancePack.create!(entity: @entity, name: "Extra Pack #{i + 1}", regime: "House", locked: false) }
end

# A document of the fund the AI has read: its one fact waits for a person
Given("the AI read these documents:") do |table|
  table.hashes.each do |row|
    fund = Fund.find_by!(name: row["fund"])
    owner = User.where(entity_id: fund.entity_id).first || FactoryBot.create(:user, entity: fund.entity)
    document = cmp_doc!(fund, marked_by: owner)
    document.update_columns(name: row["document"])
    reading = DocumentReading.create!(entity_id: fund.entity_id, document:, input_key: row["input"], status: "read", sent_at: row["days ago"].to_i.days.ago,
                                      file_checksum: DocumentReading.checksum_for(document), facts_signature: DocumentReading.signature_for(["company"]))
    # A fact already confirmed leaves nothing to do: the document is not listed
    reading.document_facts.create!(entity_id: fund.entity_id, fact_key: "company", value_type: "text", value: "Acme", source: "ai",
                                   status: row["confirmed"] == "yes" ? "confirmed" : "ai_read")
  end
end

# --- Secondaries ----------------------------------------------------------------------------------------------------

Given("{word} firm has the sales {string}") do |whose, names|
  rl_list(names).each { |name| FactoryBot.create(:secondary_sale, entity: rlm_firm(whose), name:, min_price: 100, max_price: 500) }
end

Given("the sale {string} has these offers:") do |sale_name, table|
  sale = SecondarySale.find_by!(name: sale_name)
  table.hashes.each do |row|
    investor = rlm_investor(row["investor"], sale.entity)
    offer = FactoryBot.create(:offer, entity: sale.entity, secondary_sale: sale, investor:, user: rlm_investor_user(investor),
                                      full_name: row["seller"], quantity: row["quantity"], price: row["price"])
    # A new offer is never approved: approving is a second save
    offer.update!(approved: true) if row["approved"] == "yes"
  end
end

Given("the sale {string} has {int} more offers of {string}") do |sale_name, count, investor_name|
  sale = SecondarySale.find_by!(name: sale_name)
  investor = rlm_investor(investor_name, sale.entity)
  count.times do |i|
    FactoryBot.create(:offer, entity: sale.entity, secondary_sale: sale, investor:, user: rlm_investor_user(investor), quantity: 1000 + i, price: 200)
  end
end

Given("the sale {string} has these interests:") do |sale_name, table|
  sale = SecondarySale.find_by!(name: sale_name)
  table.hashes.each do |row|
    investor = rlm_investor(row["investor"], sale.entity)
    FactoryBot.create(:interest, entity: sale.entity, secondary_sale: sale, investor:, interest_entity: investor.investor_entity,
                                 user: rlm_investor_user(investor), buyer_entity_name: row["buyer"], quantity: row["quantity"], price: row["price"])
  end
end

Given("the sale {string} has {int} more interests of {string}") do |sale_name, count, investor_name|
  sale = SecondarySale.find_by!(name: sale_name)
  investor = rlm_investor(investor_name, sale.entity)
  count.times do |i|
    FactoryBot.create(:interest, entity: sale.entity, secondary_sale: sale, investor:, interest_entity: investor.investor_entity,
                                 user: rlm_investor_user(investor), buyer_entity_name: "Extra Buyer #{i + 1}", quantity: 1000 + i, price: 200)
  end
end

# Each seller's offer matched with a buyer's interest of the same sale
Given("these allocations are made:") do |table|
  table.hashes.each do |row|
    offer = Offer.find_by!(full_name: row["seller"])
    interest = Interest.find_by!(buyer_entity_name: row["buyer"])
    FactoryBot.create(:allocation, entity: offer.entity, secondary_sale: offer.secondary_sale, offer:, interest:, quantity: row["quantity"],
                                   price: offer.price, amount: row["quantity"].to_i * offer.price, notes: row["notes"])
  end
end

Given("{int} more allocations are made from {string} to {string}") do |count, seller, buyer|
  offer = Offer.find_by!(full_name: seller)
  interest = Interest.find_by!(buyer_entity_name: buyer)
  count.times do |i|
    FactoryBot.create(:allocation, entity: offer.entity, secondary_sale: offer.secondary_sale, offer:, interest:, quantity: 1000 + i,
                                   price: offer.price, amount: 1, notes: "extra")
  end
end

When("I open the {word} of the sale {string}") do |list, sale_name|
  visit "/#{list}?secondary_sale_id=#{SecondarySale.find_by!(entity: @entity, name: sale_name).id}"
end

# --- Investment opportunities ----------------------------------------------------------------------------------------

Given("{word} firm has the opportunities {string}") do |whose, names|
  rl_list(names).each do |name|
    FactoryBot.create(:investment_opportunity, entity: rlm_firm(whose), company_name: name, tag_list: "Seed", fund_raise_amount: 50_000_000)
  end
end

Then("the opportunity cards should be {string} in any order") do |names|
  gcs_eventually { all(".company-name-text", wait: 0).map { |name| name.text.squish }.sort == rl_list(names).sort }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "cards were #{all('.company-name-text').map(&:text).inspect}"
end

Then("I should see {int} opportunity card(s)") do |count|
  expect(page).to have_css(".investment-opportunity-card", count:, wait: 20)
end

# Who may change the opportunity goes to its page; everyone else to the preview
Then("the Show button of the opportunity card {string} should open {string}") do |name, target|
  href = find(".investment-opportunity-card", text: name).find("a.btn-view-opportunity")[:href]
  expect(URI.parse(href).path).to eq(investment_opportunity_path(rlm_record("opportunity", name)))
  # The page itself chooses which of the two to show
  within_window(open_new_window) do
    visit href
    expect(page).to have_content(name)
    expect(page).to have_css(".io-preview-page-wrapper", count: target == "the preview" ? 1 : 0)
    page.current_window.close
  end
end

Given("the opportunity {string} of {word} firm has expressions of interest from {string}") do |name, whose, investors|
  opportunity = InvestmentOpportunity.find_by!(entity: rlm_firm(whose), company_name: name)
  rl_list(investors).each.with_index(1) do |investor_name, i|
    investor = rlm_investor(investor_name, opportunity.entity)
    FactoryBot.create(:expression_of_interest, investment_opportunity: opportunity, entity: opportunity.entity, investor:, investor_name:,
                                               eoi_entity: investor.investor_entity, user: rlm_investor_user(investor), amount_cents: i * 100_000_000)
  end
end

When("I open the interests in the opportunity {string}") do |name|
  visit expression_of_interests_path(investment_opportunity_id: rlm_record("opportunity", name).id)
end

# --- Approvals --------------------------------------------------------------------------------------------------------

Given("{word} firm asks for the approvals {string}") do |whose, titles|
  rl_list(titles).each.with_index(1) do |title, i|
    FactoryBot.create(:approval, entity: rlm_firm(whose), title:, due_date: Time.zone.today + i.days, response_status: "Approved,Rejected,Pending")
  end
end

Given("the approval {string} of {word} firm was answered:") do |title, whose, table|
  approval = Approval.find_by!(entity: rlm_firm(whose), title:)
  table.hashes.each do |row|
    investor = rlm_investor(row["investor"], approval.entity)
    ApprovalResponse.create!(entity: approval.entity, approval:, investor:, response_entity: investor.investor_entity, status: row["status"])
  end
end

When("I open the responses to the approval {string}") do |title|
  visit approval_responses_path(approval_id: rlm_record("approval", title).id)
end

# The count cards above the responses are links that narrow the list
When("I click the response card {string}") do |status|
  find("a[href*='status=#{status}']", match: :first).click
end

# --- Investor notices and events -----------------------------------------------------------------------------------------

Given("{word} firm has the investor notices {string}") do |whose, titles|
  rl_list(titles).each do |title|
    InvestorNotice.create!(entity: rlm_firm(whose), title:, start_date: Time.zone.today, end_date: Time.zone.today + 7.days, active: true)
  end
end

# On the 15th, so the month's grid always shows it and next month's never does
Given("{word} firm has the event {string} this month") do |whose, title|
  firm = rlm_firm(whose)
  user = User.where(entity_id: firm.id).first || FactoryBot.create(:user, entity: firm)
  start_time = Time.zone.today.change(day: 15).in_time_zone.change(hour: 10)
  Event.create!(entity: firm, owner: firm, user:, title:, start_time:, end_time: start_time + 1.hour)
end

When("I go to the next month of the calendar") do
  find(".events-nav__period a[aria-label='Next month']").click
end

When("I go back to the previous month of the calendar") do
  find(".events-nav__period a[aria-label='Previous month']").click
end

When("I search the calendar for {string}") do |text|
  find(".events-nav__search input").fill_in(with: text)
end

# As "I filter the list where", for the lists whose panel has a fixed row (the sale) above the reader's own condition:
# that row's select is disabled, so the condition is the enabled one
When("I filter the sales list where {string} {string} {string}") do |attribute, predicate, value|
  within(".show_filter", match: :first) do
    find("select.attribute-select").find("option[value='#{attribute}']").select_option
    find("select.predicate-select:not([disabled])").find("option[value='#{predicate}']").select_option
    find(".value-field-text input").fill_in(with: value)
    find(".search-button").click
  end
end
