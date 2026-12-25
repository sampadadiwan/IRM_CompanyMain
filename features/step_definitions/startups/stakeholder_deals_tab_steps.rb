# Steps for features/startups/deals/stakeholder_deals_tab.feature — the stakeholder page's Deals tab
# (investors/_stakeholder_details → DealInvestorsController#render_stakeholder_deals →
# deal_investors/_stakeholder_deals).

# Builds deals for @investor with a known step list. Each row:
#   | deal | status | steps | total |
# steps is "Title:state, ..." with state one of done / skipped / open / current+N / current-N
# (current with its due date N days from today; negative = overdue). Blank steps = a deal with no steps.
# total is the major-unit Primary Amount (secondary and fee are zero, so it is also the Total).
Given('the stakeholder is in these deals:') do |table|
  table.hashes.each do |row|
    # A deal with no default step templates, so the steps below are the only ones
    deal = FactoryBot.build(:deal, entity: @entity, name: row["deal"], skip_templates: true)
    expect(CreateDeal.call(deal:).success?).to eq(true)

    # The deal's step templates, in order
    steps = row["steps"].to_s.split(",").map(&:strip).compact_blank.map { |s| s.split(":", 2) }
    steps.each_with_index do |(title, _), i|
      DealActivity.create!(deal:, entity_id: deal.entity_id, title:, days: 5, sequence: i + 1)
    end

    # The stakeholder on the deal; its step copies are generated (inline job) from the templates above
    di = FactoryBot.create(:deal_investor, deal:, investor: @investor, entity: deal.entity, status: row["status"],
                                           primary_amount_cents: row["total"].to_i * 100,
                                           secondary_investment_cents: 0, fee_cents: 0)
    di.reload
    di.create_activities if di.deal_activities.empty?

    # Put each step copy into the state the row asks for; the current step is the one the
    # investor's deal_activity_id (a template id) points at
    current_template_id = nil
    steps.each do |title, state|
      copy = di.deal_activities.reload.find { |a| a.title == title }
      case state
      when "done" then copy.update_columns(status: "complete")
      when "skipped" then copy.update_columns(status: "skip")
      when /\Acurrent([+-]\d+)\z/
        copy.update_columns(status: "incomplete", by_date: Time.zone.today + Regexp.last_match(1).to_i.days)
        current_template_id = copy.template_id
      else copy.update_columns(status: "incomplete")
      end
    end
    # All done → parked on the last step, as the app leaves it (ImportDealInvestor#assign_current_step)
    current_template_id ||= di.deal_activities.reload.last&.template_id
    di.update_columns(deal_activity_id: current_template_id)
  end
end

Given('another stakeholder is in the deal {string}') do |deal_name|
  other = FactoryBot.create(:investor, entity_id: @entity.id,
                                       investor_entity_id: FactoryBot.create(:entity, entity_type: "Investor").id)
  deal = FactoryBot.build(:deal, entity: @entity, name: deal_name, skip_templates: true)
  expect(CreateDeal.call(deal:).success?).to eq(true)
  FactoryBot.create(:deal_investor, deal:, investor: other, entity: deal.entity)
end

Given('my firm has deals turned off') do
  @entity.permissions.unset(:enable_deals)
  @entity.save!
  @user.reload
end

# A plain employee opens the stakeholder page only with an access right on it (InvestorPolicy#show?)
Given('I am given read access to the stakeholder') do
  ar = AccessRight.new(entity_id: @entity.id, owner: @investor, user_id: @user.id)
  ar.permissions.set(:read)
  ar.save!
  @user.reload
end

Given('I am given employee access to the deal {string}') do |deal_name|
  AccessRight.create!(entity_id: @entity.id, owner: Deal.find_by!(name: deal_name), user_id: @user.id)
  @user.reload
end

When('I open the Deals tab on the stakeholder page') do
  visit(investor_path(@investor))
  # Deals sits in the Investment Details dropdown (a plain tab only when it is that menu's sole screen)
  within("#investor_tabs") { click_on("Investment Details") } unless page.has_css?("#stakeholder_deals_tab", visible: true, wait: 0)
  find("#stakeholder_deals_tab").click
  # Wait for the lazy frame to load its content
  expect(page).to have_css("#stakeholder_deals", wait: 10)
end

When('I click {string} on the Deals tab') do |label|
  within("#stakeholder_deals") { click_on(label) }
end

Then('I should not see the Deals tab') do
  visit(investor_path(@investor))
  expect(page).to have_css("#investor_tabs")
  expect(page).to have_no_css("#stakeholder_deals_tab", visible: :all)
  expect(page).to have_no_css("#deals-tab", visible: :all)
end

# | deal | status | total | health score | current step |
# One card per row, found by deal name (the list's own order is last interaction, which ties in setup);
# each cell is matched as text the card contains ("current step" against the line under the rail).
Then('the Deals tab should show these deals:') do |table|
  expected = table.hashes
  expect(page).to have_css("#stakeholder_deals .stakeholder-deal", count: expected.size)
  expected.each do |row|
    within(find("#stakeholder_deals .stakeholder-deal", text: row["deal"])) do
      expect(find(".cc-journey-title")).to have_text(row["deal"])
      expect(find(".cc-journey-title .badge")).to have_text(row["status"])
      expect(find(".deal-total")).to have_text(row["total"])
      expect(find(".deal-health-score")).to have_text(row["health score"])
      expect(find(".current-step")).to have_text(row["current step"])
    end
  end
end

Then('the last deal on the Deals tab should be {string}') do |deal_name|
  # Read again until it is so: the click before this step replaces the whole tab, and a card of the old one is gone halfway
  gcs_eventually { all("#stakeholder_deals .stakeholder-deal", wait: 0).last&.text.to_s.include?(deal_name) }
end

# Pill states left to right: done / skipped / current / open
Then('the step bar for {string} should read {string}') do |deal_name, states|
  words = { "passed" => "done", "na" => "skipped", "current" => "current", "not_yet" => "open" }
  card = find("#stakeholder_deals .stakeholder-deal", text: deal_name)
  actual = card.all(".cc-step").map { |pill| words.fetch(pill["data-step-status"]) }
  expect(actual.join(", ")).to eq(states)
end

# Colour band as the deal investor grid's Health column (> 70 success, > 30 warning, else danger)
# and the grid-style tooltip ("N of M steps complete. Pending: ..." / "All activities complete")
Then('the Health Score of {string} should be {string} with the tooltip {string}') do |deal_name, colour, tooltip|
  score = find("#stakeholder_deals .stakeholder-deal", text: deal_name).find(".deal-health-score")
  expect(score[:class]).to include("text-#{colour}")
  expect(score["data-bs-title"]).to eq(tooltip)
end

Then('the current step of {string} should be marked overdue by {string}') do |deal_name, days|
  card = find("#stakeholder_deals .stakeholder-deal", text: deal_name)
  expect(card).to have_css(".cc-now.cc-now--error")
  expect(card.find(".current-step")).to have_text("#{days} overdue")
end

Then('the Deals tab should not show {string}') do |deal_name|
  expect(page).to have_css("#stakeholder_deals")
  expect(page).to have_no_css("#stakeholder_deals .stakeholder-deal", text: deal_name)
end

Then('the Deals tab should say {string}') do |message|
  expect(find("#stakeholder_deals")).to have_text(message)
end

When('I click the deal name {string} on the Deals tab') do |deal_name|
  within("#stakeholder_deals") { click_on(deal_name) }
end

Then('I should be on the deal page for {string}') do |deal_name|
  expect(page).to have_current_path(deal_path(Deal.find_by!(name: deal_name)), ignore_query: true)
end
