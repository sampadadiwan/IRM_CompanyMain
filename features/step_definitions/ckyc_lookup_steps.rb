# frozen_string_literal: true

# Steps for features/misc/ckyc_lookup.feature (CKYC 2.0 lookup, business-rules.md › 2. Lookup).
# The hosted service is CkycFake (features/support/ckyc_fake.rb); connection helpers come from
# ckyc_2_steps.rb (Ckyc2Steps).

module CkycLookupSteps
  SOURAV = { pan: "MICPK8406Q", name: "Sourav kumar", ckyc_number: "61695549804457", reference_id: "IOV2612020001",
             mobile: "84******39", email: "so********ar@digio.in" }.freeze

  def lookup_kycs
    @lookup_kycs ||= {}
  end

  def lookup_kyc(label)
    lookup_kycs.fetch(label).reload
  end

  def lookup_investor(name)
    @lookup_investors ||= {}
    @lookup_investors[name] ||= begin
      investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} #{SecureRandom.hex(2)}")
      FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: investor_entity.name)
    end
  end

  def create_lookup_kyc(label, kind, owner, pan)
    kyc_type = kind == "non-individual" ? "non_individual" : "individual"
    lookup_kycs[label] = FactoryBot.create(:investor_kyc, entity: @entity, investor: lookup_investor(owner), kyc_type:,
                                                          full_name: owner, PAN: pan, verified: false)
  end

  def lookup_ckyc_row(label)
    lookup_kyc(label).kyc_datas.ckyc.order(:id).last
  end

  # Initiates the fake answered with mode OTP (an OTP went to the person's contacts)
  def initiates_with_otp
    ckyc_fake.otps_sent
  end
end
World(CkycLookupSteps)

# ── Setup ──

Given("Acme Capital has a Live, Connected CKYC connection and Meera is signed in") do
  steps %(
    Given Im logged in as a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund"
    Given the user has role "company_admin"
  )
  @entity.permissions.set(:enable_kycs)
  @entity.save!
  @acme_connection = ckyc_create_connection(@entity.name)
  @entity.reload.permissions.set(:enable_ckyc)
  @entity.save!
  # The fund's hosted service answers from the start (registrations reach it without a lookup first)
  ckyc_fake
end

Given("{string} is a(n) {word} KYC of {word} {word} with PAN {string}") do |label, kind, first, last, pan|
  create_lookup_kyc(label, kind, "#{first} #{last}", pan)
end

Given("{string} is a non-individual KYC of Sourav Holdings Pvt Ltd with PAN {string}") do |label, pan|
  create_lookup_kyc(label, "non-individual", "Sourav Holdings Pvt Ltd", pan)
end

Given("{string} is a KYC of Sourav Kumar saved without a PAN") do |label|
  kyc = create_lookup_kyc(label, "individual", "Sourav Kumar", "TMPPN0000T")
  kyc.PAN = nil
  kyc.save(validate: false)
end

Given("the CKYC registry has Sourav Kumar's record") do
  ckyc_fake.add_person(**CkycLookupSteps::SOURAV)
end

Given("the CKYC registry has the record of Sourav Holdings Pvt Ltd") do
  ckyc_fake.add_person(pan: "AAECS1234K", name: "Sourav Holdings Pvt Ltd", ckyc_number: "61695549809999",
                       reference_id: "IOV2612020003", legal_entity: true)
end

Given("the CKYC registry has a second record {string} for PAN {string} named {string}") do |reference_id, pan, name|
  ckyc_fake.add_duplicate(pan:, reference_id:, name:)
end

Given("Sourav Kumar's consent is on file at Acme Capital") do
  ckyc_fake.people["MICPK8406Q"].consented = true
  lookup_kyc("KYC 1").ckyc_identity.update!(consent_on_file_at: 2.days.ago)
end

Given("Beta Ventures has a KYC with PAN {string}") do |pan|
  beta = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Beta Ventures")
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "Sourav at Beta #{SecureRandom.hex(2)}")
  investor = FactoryBot.create(:investor, entity: beta, investor_entity:, investor_name: investor_entity.name)
  @beta_kyc = FactoryBot.create(:investor_kyc, entity: beta, investor:, kyc_type: "individual", PAN: pan)
end

Given("Meera has looked up {string} with the OTP") do |label|
  step %(Meera looks up "#{label}")
  step %(Meera enters the OTP "123456")
  expect(page).to have_content("CKYC Data found")
end

Given("Sourav Kumar's record was found by a search {int} days ago") do |days|
  lookup_kyc("KYC 1").ckyc_identity.update!(ckyc_reference_id: CkycLookupSteps::SOURAV[:reference_id], last_searched_at: days.days.ago)
end

Given("{int} OTPs were sent for PAN {string} in the last {int} minutes through {string} and {string}") do |count, pan, minutes, _first, _second|
  identity = CkycIdentity.find_by!(entity_id: @entity.id, pan:)
  identity.update!(otp_send_count: count, otp_sent_at: minutes.minutes.ago)
end

Given("{string} has CKYC data fetched by CKYC 1.0 for {string} at {string}") do |label, name, address|
  kyc = lookup_kyc(label)
  line1, city = address.split(", ")
  @v1_row = KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, phone: "9820012345", status: "Success",
                            external_identifier: "10012345678901",
                            response: { "success" => true, "download_response" => { "personal_details" => {
                              "pan" => kyc.PAN, "full_name" => name.upcase, "ckyc_reference_id" => "10012345678901",
                              "perm_address_line1" => line1, "perm_address_city" => city
                            } } })
end

# E53: a 1.0 search found several records and the user never picked one
Given("{string} was left choosing between CKYC 1.0 records {string} and {string}") do |label, first, second|
  kyc = lookup_kyc(label)
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, phone: "9820012345", status: KycData::MULTIPLE_FOUND,
                  response_data: { 1.hour.ago.to_s => { "search_results" => [{ "ckyc_number" => first, "name" => "SOURAV KUMAR" },
                                                                             { "ckyc_number" => second, "name" => "SOURAV K SINGH" }] } })
end

Given("Acme's CKYC connection is {string}") do |status|
  @acme_connection.update_columns(status: status.downcase)
end

Given("Acme's CKYC connection is a Connected UAT connection") do
  @acme_connection.update_columns(environment: "uat", status: "connected")
end

Given("the CKYC service does not answer searches") do
  ckyc_fake.refuse(:search, timeout: true)
end

Given("the CKYC service answers searches with HTTP {int}") do |status|
  ckyc_fake.refuse(:search, status:)
end

Given("the CKYC service answers searches with a non-JSON body") do
  ckyc_fake.refuse(:search, status: 200, body: "<html>gateway</html>")
end

Given("the CKYC service refuses downloads with {string}") do |message|
  ckyc_fake.refuse(:download, message:)
end

# ── Actions ──

When("Meera looks up {string}") do |label|
  visit fetch_ckyc_data_investor_kyc_path(lookup_kyc(label))
end

When("Meera enters the OTP {string}") do |otp|
  fill_in "otp", with: otp
  click_on "Submit"
end

When("Meera enters the OTP {string} received by {string}") do |otp, channel|
  choose channel
  fill_in "otp", with: otp
  click_on "Submit"
end

When("Meera clicks {string}") do |label|
  click_on label
end

When("Meera chooses the record {string}") do |reference_id|
  choose(find("input[name='ckyc_number'][value='#{reference_id}']")[:id])
  click_on "Use this record"
end

# The Resend OTP button stays disabled for the wait (a timer enables it); the server enforces the same wait, so
# a resend sent anyway from the signed-in browser is what this checks
When("Meera asks for another OTP") do
  row = KycData.ckyc.order(:id).last
  browser_submit :put, send_ckyc_otp_kyc_data_path(row)
end

When("Meera opens the new individual KYC form for Sourav Kumar") do
  visit new_investor_kyc_path('investor_kyc[investor_id]': lookup_investor("Sourav Kumar").id,
                              'investor_kyc[entity_id]': @entity.id, 'investor_kyc[kyc_type]': "Individual")
end

When("the PAN of {string} is changed to {string}") do |label, pan|
  visit edit_investor_kyc_path(lookup_kyc(label))
  step %(I fill in kyc "PAN" with "#{pan}")
  # the edit form is a wizard: Next through its steps to the first save button it offers
  8.times do
    break if page.has_button?("Save Draft", wait: 1) || page.has_button?("Save", exact: true, wait: 0)

    find("button.nextBtn", visible: true, match: :first).click
  end
  page.has_button?("Save Draft", wait: 0) ? click_on("Save Draft", match: :first) : click_on("Save", exact: true)
  eventually { expect(lookup_kyc(label).PAN).to eq(pan) }
end

When("{string} is deleted") do |label|
  kyc = lookup_kyc(label)
  visit investor_kyc_path(kyc)
  click_and_confirm_if_asked(find("#investor_kyc_destroy_btn"))
  eventually { expect(InvestorKyc.exists?(kyc.id)).to be(false) }
end

When("Meera opens the CKYC data of {string}") do |label|
  visit kyc_data_path(lookup_ckyc_row(label))
end

When("Meera opens the record choice of {string}") do |label|
  visit choose_ckyc_record_kyc_data_path(lookup_ckyc_row(label))
end

When("Meera opens the record choice of {string} with the return address {string}") do |label, address|
  visit choose_ckyc_record_kyc_data_path(lookup_ckyc_row(label), back_to: address)
end

# ── Outcomes ──

Then("{string} goes to the CKYC comparison of {string}") do |link_text, label|
  # the browser gives the full address; on the site, at the comparison page
  expect(URI(find_link(link_text)[:href]).request_uri).to eq(compare_ckyc_kra_kyc_datas_path(investor_kyc_id: lookup_kyc(label).id))
end

Then("the OTP screen is shown") do
  expect(page).to have_content("CKYC — Enter OTP")
  expect(page).to have_field("otp")
end

Then("the CKYC service was asked {int} time(s) to {word}") do |count, op|
  expect(ckyc_fake.calls_to(op.to_sym).size).to eq(count)
end

Then("the CKYC service was asked {int} time(s) to initiate with an OTP") do |count|
  expect(initiates_with_otp).to eq(count)
end

Then("the CKYC service was not called") do
  expect(ckyc_fake.calls).to be_empty
end

Then("no OTP was sent") do
  expect(initiates_with_otp).to eq(0)
end

Then("the CKYC identity of {string} has consent on file and CKYC number {string}") do |label, number|
  identity = lookup_kyc(label).ckyc_identity
  expect(identity.consent_on_file_at).to be_present
  expect(identity.ckyc_number).to eq(number)
end

Then("the CKYC identity of {string} has no CKYC number") do |label|
  expect(lookup_kyc(label).ckyc_identity.ckyc_number).to be_nil
end

Then("{string} has the name {string} and the record's addresses") do |label, name|
  # the browser shows the KYC once the server has copied the record: wait for the copy, not the click
  eventually do
    kyc = lookup_kyc(label).reload
    expect(kyc.full_name).to eq(name)
    expect(kyc.address).to include("Flat 402 rajendra ashram")
    expect(kyc.corr_address).to include("Linking Road Bandra")
  end
end

Then("the CKYC data of {string} shows CKYC number {string}") do |label, number|
  visit kyc_data_path(lookup_ckyc_row(label))
  expect(page).to have_content(number)
end

Then("the last initiate sent customer type {string} and no consent type") do |type|
  body = ckyc_fake.calls_to(:initiate).last.body
  expect(body["customer_type"]).to eq(type)
  expect(body).not_to have_key("consent_type")
end

Then("{string} and {string} share one CKYC identity") do |first, second|
  @shared_identity = lookup_kyc(first).ckyc_identity
  expect(@shared_identity).to be_present
  expect(lookup_kyc(second).ckyc_identity_id).to eq(@shared_identity.id)
end

Then("that identity's customer ref is {string}") do |pattern|
  expected = pattern.sub("<entity>", @entity.id.to_s).sub("<identity>", @shared_identity.id.to_s)
  expect(@shared_identity.reload.customer_ref).to eq(expected)
end

Then("that identity's PAN is {string}") do |pan|
  expect(@shared_identity.pan).to eq(pan)
end

Then("{string} and {string} have different CKYC identities") do |first, second|
  expect(lookup_kyc(first).ckyc_identity_id).not_to eq(lookup_kyc(second).ckyc_identity_id)
  expect(lookup_kyc(second).ckyc_identity_id).to be_present
end

Then("the Beta Ventures identity for PAN {string} has no consent on file") do |pan|
  identity = @beta_kyc.reload.ckyc_identity
  expect(identity.pan).to eq(pan)
  expect(identity.consent_on_file_at).to be_nil
end

Then("the form has a PAN field and no mobile number field") do
  expect(page).to have_field("individual_kyc[PAN]")
  expect(page).to have_no_field("individual_kyc[phone]")
  expect(page).to have_no_content("Mobile number")
end

Then("{string} is on the CKYC identity for PAN {string}") do |label, pan|
  expect(lookup_kyc(label).ckyc_identity.pan).to eq(pan)
end

Then("{string} has no CKYC identity") do |label|
  expect(lookup_kyc(label).ckyc_identity).to be_nil
end

Then("the OTP channel {string} is chosen") do |channel|
  expect(page).to have_checked_field(channel)
end

Then("the last download sent OTP channel {string}") do |channel|
  expect(ckyc_fake.calls_to(:download).last.body["otp_channel"]).to eq(channel)
end

Then("the call log of {string} keeps the CKYC 1.0 record of {string}") do |label, name|
  row = lookup_ckyc_row(label)
  kept = row.response_data.values.find { |entry| entry.is_a?(Hash) && entry["step"] == "ckyc_1_0_record" }
  expect(kept.dig("response", "download_response", "personal_details", "full_name")).to eq(name.upcase)
  expect(row.api_version).to eq(2)
end

Then("the call log of {string} does not contain {string} or {string} or the photo") do |label, pan, otp|
  log = lookup_ckyc_row(label).response_data.to_json
  expect(log).to include("ckyc_reference_id") # the log is there
  expect(log).not_to include(pan)
  expect(log).not_to include("\"#{otp}\"")
  expect(log).not_to include("data:image")
  expect(log).not_to include("/9j/")
end

Then("the CKYC data of {string} has status {string}") do |label, status|
  expect(lookup_ckyc_row(label).status).to eq(status)
end

Then("Acme's CKYC connection has status {string}") do |status|
  expect(@acme_connection.reload.status).to eq(status)
end

Then("CapHive operations get a {string} email") do |subject|
  expect(ActionMailer::Base.deliveries.map(&:subject)).to include(subject)
end

# ── Access (features/security/ckyc_access.feature) ──

When("I request the CKYC lookup of {string} by its URL") do |label|
  visit fetch_ckyc_data_investor_kyc_path(lookup_kyc(label))
end
