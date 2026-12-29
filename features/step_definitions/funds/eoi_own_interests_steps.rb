# Steps for features/funds/portfolio/eoi_own_interests.feature. Setup, signing in and withdrawing come from
# spv_steps.rb, eoi_manual_allocation_steps.rb and io_eoi_screens_steps.rb.

def oi_interests(name)
  ExpressionOfInterest.where(investment_opportunity_id: @io.id, investor_id: @lps[name][:investor].id).order(:id)
end

Given("{string} also has the KYC {string}") do |name, kyc_name|
  spv_kyc(name).update_columns(full_name: kyc_name)
end

Given("the firm has the note {string} and the document {string} on the interest of {string}") do |note, document, name|
  Note.create!(entity: @entity, user: @admin, owner: ma_eoi(name), details: note)
  Document.create!(entity: @entity, user: @admin, owner: ma_eoi(name), name: document, file: spv_template_file)
end

# ---------------------------------------------------------------- whose interest, and whose KYC

When("they post a new interest for {string} with no KYC") do |name|
  browser_submit(:post, expression_of_interests_path,
                 expression_of_interest: { investment_opportunity_id: @io.id, investor_id: @lps[name][:investor].id, amount: 60_000 })
end

When("they post a new interest for {string} with the KYC of {string}") do |name, owner|
  browser_submit(:post, expression_of_interests_path,
                 expression_of_interest: { investment_opportunity_id: @io.id, investor_id: @lps[name][:investor].id, amount: 60_000,
                                           investor_kyc_id: @ies_kycs.fetch(owner).id })
end

When("they change their interest to the KYC of {string}") do |owner|
  browser_submit(:patch, expression_of_interest_path(ma_eoi("Delta")), expression_of_interest: { investor_kyc_id: @ies_kycs.fetch(owner).id })
end

When("they change their interest to the investor {string}") do |other|
  browser_submit(:patch, expression_of_interest_path(ma_eoi("Delta")), expression_of_interest: { investor_id: @lps[other][:investor].id })
end

Then("it is refused and {string} still has {int} interest without a KYC") do |name, count|
  expect(page).to have_text("Access Denied")
  expect(oi_interests(name).pluck(:investor_kyc_id)).to eq([nil] * count)
  # Nor did anyone else gain one
  expect(ExpressionOfInterest.where(investment_opportunity_id: @io.id).count).to eq(4)
end

# ---------------------------------------------------------------- a new KYC for a commitment

Given("{string} and {string} each have a commitment without a KYC") do |first, second|
  fund = FactoryBot.create(:fund, entity: @entity, name: "Northstar Fund")
  @oi_commitments = [first, second].index_with do |name|
    FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor: @lps[name][:investor], investor_kyc: nil)
  end
end

# As the KYC form posts it when it was opened for a commitment (owner_id and owner_type are hidden fields)
When("they post the new KYC {string} for the commitment of {string}") do |kyc_name, owner|
  browser_submit(:post, investor_kycs_path,
                 validate: "false", owner_type: "CapitalCommitment", owner_id: @oi_commitments.fetch(owner).id,
                 investor_kyc: { entity_id: @entity.id, investor_id: @lps["Delta"][:investor].id, kyc_type: "individual", full_name: kyc_name })
end

Then("the KYC {string} is saved and the commitment of {string} has no KYC") do |kyc_name, owner|
  expect(InvestorKyc.find_by!(full_name: kyc_name).investor).to eq(@lps["Delta"][:investor])
  expect(@oi_commitments.fetch(owner).reload.investor_kyc_id).to be_nil
end

Then("the commitment of {string} has the KYC {string}") do |owner, kyc_name|
  expect(@oi_commitments.fetch(owner).reload.investor_kyc&.full_name).to eq(kyc_name)
end

# ---------------------------------------------------------------- a second interest

Then("they are not offered another interest") do
  visit(investment_opportunity_path(@io))
  expect(page).to have_content("Your interest")
  expect(page).to have_no_link("Express interest")
end

When("they choose {string} on their interest") do |kyc_name|
  click_link("Change")
  select(kyc_name, from: "expression_of_interest_investor_kyc_id")
  click_on("Save")
  expect(page).to have_content("Expression of interest was successfully updated")
end

When("they express interest of {int}, choosing from the KYCs {string}") do |amount, kyc_names|
  visit(investment_opportunity_path(@io))
  click_link("Express interest")
  # Only the ones not used here yet
  expect(page).to have_select("expression_of_interest_investor_kyc_id", options: ["Select KYC", *kyc_names.split(", ")])
  select(kyc_names.split(", ").first, from: "expression_of_interest_investor_kyc_id")
  eoi_save_new(amount)
end

Then("{string} has interests for {string}") do |name, kyc_names|
  expect(oi_interests(name).map { |eoi| eoi.investor_kyc&.full_name }).to eq(kyc_names.split(", "))
end

Then("it is not saved as {string}") do |message|
  expect(page).to have_content("This interest was not saved:")
  expect(page).to have_content(message)
end

# ---------------------------------------------------------------- withdrawn

When("the firm looks at the opportunity again") do
  sr_sign_in(@admin)
  visit(investment_opportunity_path(@io))
end

Then("it says it was withdrawn and can only be deleted") do
  expect(find("#interest_withdrawn")).to have_content("The investor withdrew this interest")
  expect(page).to have_button("Delete")
  ["Approve", "Mark as verified", "Open data room", "Link KYC"].each { |label| expect(page).to have_no_button(label) }
  expect(page).to have_no_link("Edit")
end

Then("it still has the note {string} and the document {string}") do |note, document|
  expect(find("#docs-tab")).to have_content(document)
  find("a[href='#notes-tab']").click
  expect(find("#notes_table_body")).to have_content(note)
end

Then("approving the withdrawn interest of {string} is refused") do |name|
  browser_submit(:patch, approve_expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_text("This interest was withdrawn by the investor")
  expect(ma_eoi(name)).not_to be_approved
end
