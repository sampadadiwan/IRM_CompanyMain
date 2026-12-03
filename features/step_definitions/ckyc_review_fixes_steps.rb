# Steps for the code-review fixes of 2026-12-03 (business rules X32-X36, E55-E60)

# X32
Given("{string} is an individual KYC of Sam Lee with the foreign tax id {string}") do |label, tax_id|
  create_lookup_kyc(label, "individual", "Sam Lee", tax_id)
end

# E55: as if saved before this release - no identity row and no link
Given("{string} was saved before CKYC 2.0") do |label|
  kyc = lookup_kyc(label)
  identity = kyc.ckyc_identity
  kyc.update_columns(ckyc_identity_id: nil)
  identity&.destroy!
end

When("the CKYC identity backfill runs") do
  Rails.application.load_tasks unless Rake::Task.task_defined?("ckyc:link_identities")
  Rake::Task["ckyc:link_identities"].reenable
  previous = ENV.fetch("EXECUTE", nil)
  ENV["EXECUTE"] = "1"
  expect { Rake::Task["ckyc:link_identities"].invoke }.to output(/Linked 1 KYCs/).to_stdout
ensure
  ENV["EXECUTE"] = previous
end

Then("{string} is linked to its CKYC identity") do |label|
  kyc = lookup_kyc(label)
  expect(kyc.ckyc_identity).to be_present
  expect(kyc.ckyc_identity.pan).to eq(kyc.PAN)
end

# X33: GET requests run on the read replica, where writes are refused
When("Meera opens the possible duplicates of {string} on a read-only database connection") do |label|
  path = matches_ckyc_submission_path(current_ckyc_submission(label))
  ActiveRecord::Base.while_preventing_writes { visit path }
end

Given("the CKYC service can't give the possible duplicates the first time") do
  ckyc_fake.refuse(:probable_matches, status: 503, times: 1)
end

# X34, X35: Digio's request validation answers carry only a code and a message
Given("the CKYC service answers registrations with HTTP {int} code {string} and message {string}") do |status, code, message|
  ckyc_fake.refuse(:register, status:, body: { code:, message: }.to_json)
end

Given("the CKYC service answers decisions with HTTP {int} code {string} and message {string}") do |status, code, message|
  ckyc_fake.refuse(:decide, status:, body: { code:, message: }.to_json)
end

# E56
Given("the registry answers {string} with status {string} on a confirmed match and remarks {string}") do |label, status, remarks|
  ref = ckyc_identity_of(label).customer_ref
  ckyc_fake.statuses[ref].clear
  ckyc_fake.queue_status(ref, { status:, record_status: "CONFIRM_MATCH", remarks: })
end

# E57
Given("{string} has the full name {string}") do |label, name|
  lookup_kyc(label).update_columns(full_name: name)
end

When("Meera clears the middle name in the CKYC details of {string}") do |label|
  step %(Meera opens the CKYC details of "#{label}")
  fill_in "ckyc_details[middle_name]", with: ""
  click_on "Save CKYC details"
end

Then("the CKYC details of {string} would send the middle name {string}") do |label, middle|
  details = Ckyc::RegistrationDetails.for(lookup_kyc(label))
  expect(details.middle_name.to_s).to eq(middle)
  expect(Ckyc::RegistrationPayload.new(lookup_kyc(label), details:).payload.dig(:personal_details, :middle_name).to_s).to eq(middle)
end

# X36
Given("the photograph picked for {string} is a PNG file") do |label|
  kyc = lookup_kyc(label)
  png = ckyc_doc(kyc, "Photo PNG", Rails.public_path.join("sample_uploads/signature.png"))
  kyc.update_columns(ckyc_details: kyc.ckyc_details.merge("photo_document_id" => png.id))
end

# E58
When("Meera saves the CKYC details of {string} with Aadhaar number {string} as proof of address") do |label, number|
  step %(Meera opens the CKYC details of "#{label}")
  select "Proof of possession of Aadhaar", from: "ckyc_details[poa_type]"
  fill_in "ckyc_details[poa_number]", with: number
  click_on "Save CKYC details"
end

Then("the saved CKYC details of {string} hold the proof of address number {string}") do |label, number|
  expect(lookup_kyc(label).ckyc_details["poa_number"]).to eq(number)
end

# E59
Given("{string}'s person has the search reference {string} from {int} days ago") do |label, ref, days|
  ckyc_identity_of(label).update!(ckyc_reference_id: ref, last_searched_at: days.days.ago)
end

Then("the CKYC identity of {string} has no search reference") do |label|
  expect(ckyc_identity_of(label).ckyc_reference_id).to be_nil
end

Given("the CKYC service refuses the next initiate with {string}") do |message|
  ckyc_fake.refuse(:initiate, status: 400, message:, times: 1)
end

# E60
Given("the CKYC registry no longer has Sourav Kumar's record") do
  ckyc_fake.remove_person("MICPK8406Q")
end

Then("the CKYC details form does not show {string}") do |text|
  expect(page).to have_no_content(text)
  expect(page).to have_no_field(with: text)
end

# ── Second review of the fixes (2026-12-03) ──

# E56: the match is noted with its number first, then the registry rejects the submission
Given("the registry matches {string} to CKYC number {string}, then rejects it with remarks {string}") do |label, number, remarks|
  ref = ckyc_identity_of(label).customer_ref
  ckyc_fake.statuses[ref].clear
  ckyc_fake.queue_status(ref, { status: "AWAITING_RESPONSE", record_status: "CONFIRM_MATCH", ckyc_no: number },
                         { status: "REJECTED", remarks: })
end

# E61
When("Meera saves the CKYC details of {string} without changing them") do |label|
  step %(Meera opens the CKYC details of "#{label}")
  click_on "Save CKYC details"
end

# X37
Then("the CKYC identity of {string} still has the search reference {string}") do |label, ref|
  expect(ckyc_identity_of(label).reload.ckyc_reference_id).to eq(ref)
end

# X38
Given("the CKYC service answers registrations with HTTP {int} and a page that isn't JSON") do |status|
  ckyc_fake.refuse(:register, status:, body: "<html><body>Bad Request</body></html>")
end

Then("the CKYC submission of {string} has the remark {string}") do |label, text|
  expect(current_ckyc_submission(label).reload.remarks).to include(text)
end

# X39
Given("the CKYC service answers registrations again") do
  ckyc_fake.heal(:register)
end

# X41, X42: how Digio answers when CERSAI refuses its login (seen on staging 2026-12-03): HTTP 200,
# success false, and search_results present but null
Given("the CKYC registry refuses the service's login") do
  ckyc_fake.refuse(:search, status: 200, body: {
    success: false, error_message: "CKYC 2.0 token rejected (no error description) for reId TBRC00369",
    search_response: nil, search_results: nil, id_type: "PAN", search_key: nil, id_value: "ABCDE1234F"
  }.to_json)
end

Then("the page does not mention {string}") do |text|
  expect(page).to have_no_content(text)
end

Then("the CKYC data of {string} is not marked {string}") do |label, status|
  expect(lookup_ckyc_row(label)&.status).not_to eq(status)
end

# X47, X48: only a company admin sets the CkycOfficer tag and the officer's details
Given("Acme employee Ravi Iyer, not a company admin, is signed in") do
  @ravi = FactoryBot.create(:user, entity: @entity, first_name: "Ravi", last_name: "Iyer")
  expect(@ravi.has_cached_role?(:company_admin)).to be(false)
  sr_sign_in(@ravi)
end

When("Ravi saves his own profile with tags {string} and CKYC number {string}") do |tags, ckyc_id|
  browser_submit :patch, user_path(@ravi), { user: { tag_list: tags, ckyc_officer_designation: "Analyst",
                                                     ckyc_officer_emp_code: "EMP099", ckyc_officer_ckyc_id: ckyc_id,
                                                     properties: { ckyc_officer_ckyc_id: ckyc_id } } }
end

Then("Ravi's tags are {string}") do |tags|
  expect(@ravi.reload.tag_list).to eq(tags)
end

Then("Ravi has no CKYC officer details") do
  expect(@ravi.reload.json_fields.slice(*User::CKYC_OFFICER_KEYS)).to be_empty
end

When("Meera saves Neha Rao's user with only the custom field {string} set to {string}") do |key, value|
  browser_submit :patch, user_path(@ckyc_officer), { user: { properties: { key => value } } }
end

Then("Neha Rao is still a CKYC officer with CKYC number {string}") do |ckyc_id|
  @ckyc_officer.reload
  expect(@ckyc_officer).to be_ckyc_officer
  expect(@ckyc_officer.ckyc_officer_ckyc_id).to eq(ckyc_id)
  expect(@ckyc_officer.json_fields["nickname"]).to eq("Neha")
end
