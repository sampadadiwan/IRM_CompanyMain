# Steps for features/core/investor_kyc_commitments_tab.feature — the KYC page's Commitments tab and the
# "KYC verified" popup (investor_kycs/_verified_modal) shown straight after Verify.

def kyc_tab_commitment(folio_id, fund_name, investor_kyc:)
  entity = @investor_kyc.entity
  fund = Fund.find_by(entity_id: entity.id, name: fund_name) ||
         FactoryBot.create(:fund, entity_id: entity.id, name: fund_name, currency: "INR", unit_types: "Series A")
  FactoryBot.create(:capital_commitment, fund:, entity:, investor: @investor, investor_kyc:,
                                         folio_id:, unit_type: "Series A")
end

Given("the KYC is linked to a commitment with folio {string} in fund {string}") do |folio_id, fund_name|
  kyc_tab_commitment(folio_id, fund_name, investor_kyc: @investor_kyc)
end

Given("the investor has another commitment with folio {string} not linked to the KYC") do |folio_id|
  kyc_tab_commitment(folio_id, "Other Fund", investor_kyc: nil)
end

Then("the KYC page should have a {string} tab") do |label|
  expect(page).to have_css("#kyc_commitments_tab_link", text: label)
  expect(page).to have_css("#commitments-tab turbo-frame#capital_commitments_frame", visible: :all)
end

# The tab is a lazy turbo-frame (no JS under rack_test): load the frame's own URL, as the browser would
Then("the KYC's commitments list should show folio {string}") do |folio_id|
  visit find("#commitments-tab turbo-frame#capital_commitments_frame", visible: :all)["src"]
  expect(page).to have_text(folio_id)
end

Then("the KYC's commitments list should not show folio {string}") do |folio_id|
  expect(page).to have_no_text(folio_id)
end

When("I click Verify on the KYC page") do
  find("#investor_kyc_toggle_verified_btn", text: "Verify").click
end

When("I click UnVerify on the KYC page") do
  find("#investor_kyc_toggle_verified_btn", text: "UnVerify").click
end

Then("the KYC should not be verified") do
  expect(page).to have_text("successfully unverified") # the toggle's redirect notice: the request has finished
  expect(InvestorKyc.find(@investor_kyc.id).verified).to be(false)
end

Then("I should be on the KYC page with tab {string}") do |tab|
  uri = URI(current_url)
  expect(uri.path).to eq(investor_kyc_path(@investor_kyc))
  expect(Rack::Utils.parse_query(uri.query)["tab"]).to eq(tab)
end

Then("I should be on the KYC page without a tab") do
  uri = URI(current_url)
  expect(uri.path).to eq(investor_kyc_path(@investor_kyc))
  expect(Rack::Utils.parse_query(uri.query.to_s)).not_to have_key("tab")
end

Then("the KYC verified popup should say {string}") do |text|
  within("#kycVerifiedModal", visible: :all) { expect(page).to have_text(:all, text) }
end

Then("the KYC verified popup should list {string} with an Open commitment link") do |title|
  commitment = @investor_kyc.capital_commitments.first
  within("#kycVerifiedModal", visible: :all) do
    item = find(".action-summary__item", text: title, visible: :all)
    expect(item).to have_link("Open commitment", href: capital_commitment_path(commitment), visible: :all)
  end
end

Then("there should be no KYC verified popup") do
  expect(page).to have_css(".breadcrumbs")
  expect(page).to have_no_css("#kycVerifiedModal", visible: :all)
end
