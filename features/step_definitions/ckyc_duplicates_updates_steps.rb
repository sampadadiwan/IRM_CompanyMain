# frozen_string_literal: true

# Steps for features/misc/ckyc_duplicates_updates.feature (CKYC 2.0 possible duplicates and updates).
# Registration helpers come from ckyc_registration_steps.rb.

module CkycDuplicatesSteps
  def ckyc_match_photo
    @ckyc_match_photo ||= Base64.strict_encode64(Rails.public_path.join("sample_uploads/example_pan.jpeg").binread)
  end

  # Two records shaped like guide 6.7's probable_match_record (2.0 adds gender, mobile, email, %)
  def ckyc_matches
    [
      { "ckyc_number" => "10042416186717", "applicant_name" => "PRIYA SHAH", "applicant_fathers_or_spouse_name" => "RAKESH SHAH",
        "age" => "35", "gender" => "F", "mobile" => "98******45", "email" => "pr******ah@gmail.com", "matching_percentage" => "92",
        "fields_matched" => %w[NAME DOB], "photograph" => ckyc_match_photo },
      { "ckyc_number" => "10042416180001", "applicant_name" => "PRIYA S", "applicant_fathers_or_spouse_name" => "RAMESH S",
        "age" => "52", "gender" => "F", "mobile" => "91******10", "email" => nil, "matching_percentage" => "61",
        "fields_matched" => %w[NAME], "photograph" => ckyc_match_photo }
    ]
  end

  def current_ckyc_submission(label)
    ckyc_identity_of(label).current_submission
  end
end
World(CkycDuplicatesSteps)

Given("the registry will report {int} possible duplicates for {string}") do |count, label|
  ref = ckyc_identity_of(label).customer_ref
  ckyc_fake.statuses[ref].clear
  ckyc_fake.queue_status(ref, { status: "AWAITING_DECISION_REQUEST", expiring_in: 15 })
  ckyc_fake.set_matches(ref, ckyc_matches.first(count))
end

Given("the permanent address of {string} is changed to {string}, pincode {string} and re-verified") do |label, line1, pincode|
  kyc = lookup_kyc(label)
  details = kyc.ckyc_details.merge("perm_line1" => line1, "perm_line2" => "", "perm_city" => "Prayagraj", "perm_pincode" => pincode,
                                   "perm_state" => "UP", "perm_district" => "996")
  kyc.update_columns(ckyc_details: details, verified: true, updated_at: 1.minute.from_now)
end

Given("the decision deadline for {string} passed yesterday") do |label|
  current_ckyc_submission(label).update!(decision_deadline_on: Date.yesterday)
end

Given("the CKYC service refuses decisions with {string}") do |message|
  ckyc_fake.refuse(:decide, status: 400, message:)
end

Given("the registry answers {string} with status {string}, CKYC number {string} and remarks {string}") do |label, status, number, remarks|
  ref = ckyc_identity_of(label).customer_ref
  ckyc_fake.statuses[ref].clear
  ckyc_fake.queue_status(ref, { status:, ckyc_no: number, remarks: })
end

# X24: a submission of the label's person waiting for a decision, made directly
Given("{string} has a registration awaiting a decision") do |label|
  kyc = lookup_kyc(label)
  submission = CkycSubmission.create!(entity_id: kyc.entity_id, ckyc_identity: kyc.ckyc_identity, investor_kyc: kyc, kind: "registration",
                                      status: "awaiting_decision", submitted_by: @user, decision_deadline_on: 10.days.from_now.to_date,
                                      matches: { "probable_match_record" => ckyc_matches })
  kyc.ckyc_identity.update!(current_submission_id: submission.id, ckyc_status: "awaiting_decision")
end

When("{word} opens the possible duplicates of {string}") do |_who, label|
  visit matches_ckyc_submission_path(current_ckyc_submission(label))
end

When("Meera chooses {string} on {string}") do |button, number|
  within("#match_#{number}") { click_button button }
end

When("the daily CKYC decision sweep runs") do
  CkycDecisionExpiryJob.perform_now
end

When("Meera clicks the button to send the update") do
  find("button", text: /Send update from KYC/).click
end

When(/^(?:\w+ posts|I post) the decision "([^"]*)" for "([^"]*)"$/) do |decision, label|
  # no button offers it (the submission isn't waiting): sent from the signed-in browser, as a forged post would be
  browser_submit :post, decide_ckyc_submission_path(current_ckyc_submission(label)), { decision: }
end

Then("the possible duplicates list {string} with {string}, {string}, {string}, {string}, {string}, {string}, {string}") do |number, *values|
  row = page.find("#match_#{number}")
  values.compact_blank.each { |value| expect(row).to have_text(value) }
end

Then("each possible duplicate shows a photo") do
  rows = page.all("#ckyc_matches tbody tr")
  expect(rows.size).to be_positive
  rows.each { |row| expect(row).to have_css("img[src^='data:image/jpeg;base64,']") }
end

Then("the CKYC service was sent the decision {string} for {string}") do |decision, number|
  body = ckyc_fake.calls_to(:decide).last.body
  expect(body.values_at("response", "ckyc_number")).to eq([decision, number])
end

Then("the CKYC service was sent the decision {string}") do |decision|
  body = ckyc_fake.calls_to(:decide).last.body
  expect(body["response"]).to eq(decision)
  expect(body).not_to have_key("ckyc_number")
end

Then("the saved possible duplicates of {string} keep no photos") do |label|
  records = ckyc_submissions_of(label).last.match_records
  expect(records).to be_present
  expect(records.pluck("photograph").compact).to be_empty
end

Then("the last registration was an update of CKYC number {string}") do |number|
  request = last_registration["register_ckyc_request"]
  expect(request.values_at("is_update_operation", "ckyc_no")).to eq([true, number])
end

Then("the last registration sent the permanent address {string}, pincode {string}, state {string}, district {string}") do |line1, pincode, state, district|
  details = last_registration.dig("register_ckyc_request", "personal_details")
  expect(details.values_at("perm_address_line1", "perm_address_pincode", "perm_address_state", "perm_address_dist"))
    .to eq([line1, pincode, state, district])
end

Then("the update confirmation names {string} as the KYC to send") do |label|
  expect(page.find("#ckyc_update_source")).to have_text("KYC ##{lookup_kyc(label).id}")
end
