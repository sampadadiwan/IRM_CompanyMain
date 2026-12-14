# Steps for: features/kyc/investor_kyc_card_view.feature
#
# The stakeholder page's KYC tab shows each KYC as a card (Cards, the default) or a grid row (Grid), switched by
# the buttons in the tab's header (investor_kycs/_index.html.erb, investor_users_view_controller.js). Both views
# are on the page, one hidden, so Capybara's default (visible only) finds the one on screen.

# A KYC of the Background's investor in one of three states; the card's badge reads them (InvestorKycsHelper)
Given("the investor has a {string} KYC for {string}") do |state, full_name|
  # KC-E1: the verified KYC is also completed, so the badge must prefer Verified
  flags = { "verified" => { verified: true, completed_by_investor: true },
            "completed" => { verified: false, completed_by_investor: true },
            "pending" => { verified: false, completed_by_investor: false } }.fetch(state)
  FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, full_name:, kyc_type: "individual", **flags)
end

# The KYC card of the named KYC (id card_investor_kyc_<id>, from _card)
def investor_kyc_card(full_name)
  kyc = InvestorKyc.find_by!(investor_id: @investor.id, full_name:)
  find("#card_investor_kyc_#{kyc.id}")
end

When("I open the stakeholder's KYC tab") do
  # A fresh visit each time, so "remembers the choice" is read from the cookie, not the page's state
  visit(investor_path(@investor))
  click_tab("KYC") # under the stakeholder page's Investment Details dropdown
  # The tab's list loads lazily into its frame: wait for its view buttons
  expect(page).to have_selector("#investor_kycs_cards_view")
end

When("I switch the KYC tab to the {string} view") do |view|
  find("#investor_kycs_#{view}_view").click
end

Then("the KYC tab shows the {string} view") do |view|
  # The chosen pane is on screen, the other hidden, and its button pressed
  %w[cards grid].each do |name|
    expect(page).to have_selector("#investor_kycs_#{name}", visible: name == view ? true : :hidden)
  end
  expect(page).to have_selector("#investor_kycs_#{view}_view.active")
end

Then("the KYC card for {string} shows the status {string}") do |full_name, status|
  # The status badge in the card's header
  expect(investor_kyc_card(full_name).find(".card-header .badge")).to have_text(status, exact: true)
end

Then("the KYC card for {string} lists the grid column {string} as {string}") do |full_name, label, value|
  # One label / value line per grid column (GridCardHelper#grid_card_fields)
  line = investor_kyc_card(full_name).find(".card-body .row", text: label)
  expect(line).to have_text(value)
end

Then("the KYC card for {string} offers {string}") do |full_name, button|
  # The grid row's buttons, shared through investor_kycs/_actions
  expect(investor_kyc_card(full_name).find(".card-footer")).to have_link(button)
end

Then("the KYC card for {string} does not offer {string}") do |full_name, button|
  # KC-E2: the policy hides the button (a verified KYC cannot be edited), same as the grid row
  expect(investor_kyc_card(full_name).find(".card-footer")).to have_no_link(button)
end

When("I click {string} on the KYC card for {string}") do |button, full_name|
  investor_kyc_card(full_name).find(".card-footer").click_link(button)
end

Then("I am on the KYC page for {string}") do |full_name|
  kyc = InvestorKyc.find_by!(investor_id: @investor.id, full_name:)
  expect(page).to have_current_path(investor_kyc_path(kyc))
end

Then("the KYC grid lists {string}") do |full_name|
  # The RansackTable's row for that KYC (id investor_kyc_<id>), on screen
  kyc = InvestorKyc.find_by!(investor_id: @investor.id, full_name:)
  expect(page).to have_selector("#investor_kyc_#{kyc.id}", text: full_name)
end

When("I open the firm-wide KYC list") do
  visit(investor_kycs_path)
end

Then("the KYC list offers no card view") do
  # No Cards / Grid buttons and no cards: the list is the grid alone
  expect(page).to have_selector("table#investor_kycs")
  expect(page).to have_no_selector("#investor_kycs_cards_view", visible: :all)
  expect(page).to have_no_selector("[id^='card_investor_kyc_']", visible: :all)
end
