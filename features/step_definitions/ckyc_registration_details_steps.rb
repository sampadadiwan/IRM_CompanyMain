# frozen_string_literal: true

# Steps for features/misc/ckyc_registration_details.feature (CKYC 2.0 phase 5). KYC helpers come from
# ckyc_lookup_steps.rb.

Given("CERSAI's district master is loaded for {string}") do |states|
  CkycDistrict.import!(only: states.split(",").map(&:strip))
end

# An officer is one of Acme's employees tagged CkycOfficer: "Name | Designation | Emp code | CKYC id"
Given("Acme's CKYC verifying officers are {string}") do |line|
  name, designation, emp_code, ckyc_id = line.split("|").map(&:strip)
  first, last = name.split(" ", 2)
  @ckyc_officer = FactoryBot.create(:user, entity: @entity, first_name: first, last_name: last, tag_list: User::CKYC_OFFICER_TAG,
                                           ckyc_officer_designation: designation, ckyc_officer_emp_code: emp_code,
                                           ckyc_officer_ckyc_id: ckyc_id)
end

Given("{string} has a KRA result with permanent address {string}, {string}, {string}, pincode {string}") do |label, line1, line2, city, pincode|
  kyc = lookup_kyc(label)
  address = { "address_line1" => line1, "address_line2" => line2, "city" => city, "state" => "027", "pin_code" => pincode }
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "kra", PAN: kyc.PAN, birth_date: kyc.birth_date || Date.new(1990, 1, 1),
                  status: "Success",
                  response: { "kyc_information" => { "status" => "Validated", "status_code" => "007" },
                              "personal_information" => { "pan_number" => kyc.PAN, "name" => kyc.full_name.upcase },
                              "contact_information" => { "email_address" => "priya@example.com", "mobile_number" => "9820012345",
                                                         "permanent_address" => address, "correspondence_address" => address } })
end

Given("{string} has documents {string}, {string} and {string}") do |label, *names|
  kyc = lookup_kyc(label)
  names.each do |name|
    Document.create!(entity_id: kyc.entity_id, owner: kyc, user: @user, name:,
                     file: Rails.public_path.join("sample_uploads/example_pan.jpeg").open("rb"))
  end
end

When("Meera opens the CKYC details of {string}") do |label|
  visit ckyc_details_investor_kyc_path(lookup_kyc(label))
end

When("Meera fills in the CKYC details of {string} completely") do |label|
  step %(Meera opens the CKYC details of "#{label}")
  select "MS", from: "ckyc_details[prefix]"
  select "Female", from: "ckyc_details[gender]"
  select "Father", from: "ckyc_details[relation_flag]"
  fill_in "ckyc_details[relation_first_name]", with: "Rakesh"
  fill_in "ckyc_details[relation_last_name]", with: "Shah"
  select "Passport", from: "ckyc_details[poa_type]"
  fill_in "ckyc_details[poa_number]", with: "Z1234567"
  select "Neha Rao — Compliance Manager", from: "ckyc_details[officer_user_id]"
  fill_in "ckyc_details[declaration_place]", with: "Mumbai"
  select "Photo", from: "ckyc_details[photo_document_id]"
  select "PAN card", from: "ckyc_details[pan_document_id]"
  select "Passport", from: "ckyc_details[poa_document_id]"
  lookup_kyc(label).update_columns(birth_date: Date.new(1991, 3, 4))
  click_on "Save CKYC details"
end

When("Meera saves the CKYC details of {string} with permanent state {string} and pincode {string}") do |label, state, pincode|
  step %(Meera opens the CKYC details of "#{label}")
  fill_in "ckyc_details[perm_line1]", with: "1 Station Road"
  fill_in "ckyc_details[perm_city]", with: "Ahmedabad"
  select CkycDistrict.state_name(state), from: "ckyc_details[perm_state]"
  fill_in "ckyc_details[perm_pincode]", with: pincode
  click_on "Save CKYC details"
end

When("Meera saves the CKYC details of {string} without a photo or officer") do |label|
  step %(Meera opens the CKYC details of "#{label}")
  click_on "Save CKYC details"
end

When("Meera saves the CKYC details of {string} with the current address the same as the permanent {string}, pincode {string}") do |label, line1, pincode|
  step %(Meera opens the CKYC details of "#{label}")
  fill_in "ckyc_details[perm_line1]", with: line1
  fill_in "ckyc_details[perm_city]", with: "Prayagraj"
  fill_in "ckyc_details[perm_pincode]", with: pincode
  check "ckyc_details[perm_current_same]"
  click_on "Save CKYC details"
end

When("Meera saves the CKYC details of {string} with relation {string} and no name") do |label, relation|
  step %(Meera opens the CKYC details of "#{label}")
  select relation, from: "ckyc_details[relation_flag]"
  fill_in "ckyc_details[relation_first_name]", with: ""
  click_on "Save CKYC details"
end

When("Meera types the pincode {string} in the permanent address of {string}") do |pincode, label|
  visit ckyc_details_investor_kyc_path(lookup_kyc(label))
  fill_in "ckyc_details[perm_pincode]", with: pincode
  find_field("ckyc_details[perm_pincode]").send_keys(:tab) # the change event runs ckyc-district#narrow
end

When("Meera sends CKYC details for {string} with {string} {string} and {string} {string}") do |label, key1, value1, key2, value2|
  browser_submit :patch, update_ckyc_details_investor_kyc_path(lookup_kyc(label)),
                 { ckyc_details: { first_name: "Sourav", key1 => value1, key2 => value2 }, key1 => value1, key2 => value2 }
end

Then("the CKYC details show {string} {string}, {string} {string}, {string} {string}") do |*pairs|
  pairs.each_slice(2) { |field, value| expect(page).to have_field("ckyc_details[#{field}]", with: value) }
end

Then("the CKYC details show state {string} and district {string} for the permanent address") do |state, district|
  expect(page).to have_select("ckyc_details[perm_state]", selected: CkycDistrict.state_name(state))
  expect(page).to have_select("ckyc_details[perm_district]", selected: district)
end

Then("the officer list offers {string}") do |label|
  expect(page).to have_select("ckyc_details[officer_user_id]", with_options: [label])
end

Then("the saved CKYC details of {string} have current address {string}, pincode {string}, state {string}, district {string}") do |label, line1, pincode, state, district|
  saved = lookup_kyc(label).ckyc_details
  expect(saved.values_at("curr_line1", "curr_pincode", "curr_state", "curr_district")).to eq([line1, pincode, state, district])
end

Then("only the district {string} is offered for the permanent address") do |name|
  # the blank option, then the pincode's districts (the list is rebuilt by the page once the answer arrives)
  expect(page).to have_select("ckyc_details[perm_district]", options: ["", name], wait: 10)
end

Then("the CKYC identity of {string} is not registered and has no CKYC number") do |label|
  identity = lookup_kyc(label).ckyc_identity
  expect(identity.ckyc_status).to eq("not_registered")
  expect(identity.ckyc_number).to be_nil
end

Then("the saved CKYC details of {string} have no {string} or {string}") do |label, key1, key2|
  saved = lookup_kyc(label).ckyc_details
  expect(saved).to be_present
  expect(saved.keys).not_to include(key1, key2)
end

# E63, X46: officers are tagged employees
Then("the officer list does not offer {string}") do |label|
  expect(page).to have_no_select("ckyc_details[officer_user_id]", with_options: [label])
end

When("Neha Rao's user is deactivated") do
  @ckyc_officer.update!(active: false)
end

When("Neha Rao's CkycOfficer tag is removed") do
  @ckyc_officer.update!(tag_list: "")
end

When("a company admin tags {string} as a CKYC officer with CKYC number {string}") do |name, ckyc_id|
  first, last = name.split(" ", 2)
  @tagged = FactoryBot.create(:user, entity: @entity, first_name: first, last_name: last)
  @tagged_ok = @tagged.update(tag_list: User::CKYC_OFFICER_TAG, ckyc_officer_designation: "Analyst", ckyc_officer_emp_code: "EMP077",
                              ckyc_officer_ckyc_id: ckyc_id)
end

Then("the tag is refused with {string}") do |message|
  expect(@tagged_ok).to be(false)
  expect(@tagged.errors.full_messages.join("; ")).to include(message)
end
