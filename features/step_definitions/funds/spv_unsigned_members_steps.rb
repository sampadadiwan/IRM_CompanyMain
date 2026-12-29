# Steps for features/funds/spv_unsigned_members.feature. The SPV, its members and their call come from
# kyc/us_spv_eligibility_steps.rb.

def um_commitment(name)
  CapitalCommitment.find_by!(fund_id: us_fund.id, investor_id: us_kyc(name).investor_id)
end

def um_document(name, **attributes)
  Document.create!(entity: @entity, user: @user, owner: um_commitment(name), name: "#{name} agreement", file: spv_template_file, **attributes)
end

Given("the agreement of {string} was signed online") do |name|
  # As the e-sign providers leave it once every signer has signed
  um_document(name).update_columns(sent_for_esign: true, esign_status: "completed")
end

Given("the agreement of {string} was signed on paper and uploaded") do |name|
  um_document(name, owner_tag: "Signed")
end

Given("one of the two signers of the agreement of {string} has signed") do |name|
  spv_document_out_for_signature(um_commitment(name), signed: true)
end

Given("{string} is an ordinary fund") do |name|
  us_fund(name).update_columns(vehicle_type: nil, market: nil)
end

When("I start a new call of {string}") do |name|
  fund = us_fund(name)
  visit(new_capital_call_path('capital_call[fund_id]': fund.id, 'capital_call[entity_id]': fund.entity_id))
  expect(page).to have_content("Creating a Capital Call")
end

When("I open the call") do
  visit(capital_call_path(@call))
  expect(page).to have_content(@call.name)
end

Then("only {string} is listed as not having signed: {string}") do |name, why|
  expect(page).to have_css("#spv_members_unsigned tbody tr", count: 1)
  expect(find("#spv_members_unsigned tbody tr")).to have_content(name).and have_content(why)
end

Then("the call form can still be filled in") do
  # The guided steps are open and the last one's Save is there
  click_button("Classic Form")
  expect(page).to have_button("Save", disabled: false)
end

Then("the list opens the commitment of {string}") do |name|
  expect(find("#spv_members_unsigned")).to have_link("Open commitment", href: capital_commitment_path(um_commitment(name)))
end

Then("nobody is listed as not having signed") do
  expect(page).to have_no_css("#spv_members_unsigned")
end
