require 'cucumber/rspec/doubles'
require 'net/http'
require 'uri'

Given('there is an existing portfolio company {string}') do |arg1|
  steps %(
    Given there is an existing investor entity "#{arg1}"
  )
  @investor = FactoryBot.build(:investor, investor_entity_id: @investor_entity.id, entity_id: @entity.id, category: "Portfolio Company")
  key_values(@investor, arg1)
  @investor.save!

  puts "\n####Portfolio Company####\n"
  puts @investor.to_json
  @portfolio_company = @investor
end

Given('there is an existing investor {string} with {string} users') do |arg1, count|
  steps %(
        Given there is an existing investor entity "#{arg1}"
    )
  @investor = FactoryBot.create(:investor, investor_entity_id: @investor_entity.id, entity_id: @entity.id, investor_name: @investor_entity.name)
  key_values(@investor, arg1)
  @investor.save!
  (1..count.to_i).each do
    @investor_user = FactoryBot.create(:user, entity: @investor_entity)
    @investor_access = InvestorAccess.create!(investor: @investor, user: @investor_user,
                                              entity_id: @investor.entity_id,
                                              first_name: @investor_user.first_name,
                                              last_name: @investor_user.last_name,
                                              email: @investor_user.email, approved: true)

    puts "\n####Investor User####\n"
    puts @investor_user.to_json
    puts "\n####Investor Access####\n"
    puts @investor_access.to_json
  end

  puts "\n####Investor####\n"
  puts @investor.to_json
end

Given('the investor users have the role {string}') do |role|
  @investor.users.each do |user|
    user.add_role(role)
  end
end

Given('there are {string} existing investor {string} with {string} users') do |count, arg1, emp_count|
  (1..count.to_i).each do
    steps %(
      Given there is an existing investor "#{arg1}" with "#{emp_count}" users
    )
  end
end

Given('there are {string} existing investor {string}') do |count, arg1|
  (1..count.to_i).each do
    steps %(
      Given there is an existing investor "#{arg1}"
    )
  end
end

Given('Given I upload an investors file large for the fund') do
  visit(investors_path)
  click_on("Actions")
  click_on("Upload")
  # sleep(3)
  fill_in('import_upload_name', with: "Test Investor Upload")
  attach_file('files[]', File.absolute_path('./public/sample_uploads/investors-large.xlsx'), make_visible: true)
  wait_for_upload('./public/sample_uploads/investors-large.xlsx') # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  # sleep(5)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep(4)
end

Given('the investors have approved investor access') do
  @entity.investors.each do |investor|
    FactoryBot.create(:investor_access, investor: investor, entity: investor.entity, approved: true)
  end
end

Given('Given I upload an investors file for the fund') do
  type = "Investor"
  @import_file = "fund_investors.xlsx"
  iu = ImportUpload.create!(entity: @fund.entity, owner: @fund, import_type: type, name: "Import #{type}", user_id: @user.id, import_file: File.open(File.absolute_path("./public/sample_uploads/#{@import_file}")))
  ImportUploadJob.perform_now(iu.id)
  iu.reload
  expect(iu.failed_row_count).to eq(0)
end

# Given('Given I upload an investors file for the fund') do
#   visit(investors_path)
#   click_on("Actions")
#   click_on("Upload")
#   #sleep(1)
#   fill_in('import_upload_name', with: "Test Investor Upload")
#   attach_file('files[]', File.absolute_path('./public/sample_uploads/fund_investors.xlsx'), make_visible: true)
#   sleep(2)
#   click_on("Save")
#   expect(page).to have_content("Import Upload:")
#   #sleep(2)
#   ImportUploadJob.perform_now(ImportUpload.last.id)
# end

Given('Given I upload investors file {string} for the fund') do |file_name|
  visit(investors_path)
  click_on("Actions")
  click_on("Upload")
  # sleep(1)
  fill_in('import_upload_name', with: "Investor Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{file_name}"), make_visible: true)
  wait_for_upload("./public/sample_uploads/#{file_name}") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep(2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
end

Then('Aml Report should be generated for each investor kyc') do
  investor_kycs = @entity.investor_kycs
  investor_kycs.each do |kyc|
    next if kyc.full_name.blank?

    expect(kyc.aml_reports.count).not_to eq(0)
    kyc.aml_reports.each do |report|
      expect(report.name).to eq(kyc.full_name)
    end
  end
end

Given('Given Entity has ckyc_enabled kra_enabled set to true') do
  @entity.update(enable_kycs: true)
  @user.permissions.set(:enable_kycs)
  @user.save!
  @user.reload
  @entity.entity_setting.update(kra_enabled: true, ckyc_enabled: true, fi_code: "123456", aml_enabled: true)
  @investor = FactoryBot.create(:investor, entity: @entity, investor_entity: Entity.first)
end

Given('I create a new InvestorKyc with pan {string}') do |_string|
  allow_any_instance_of(KycVerify).to receive(:search_ckyc).and_return({ "success" => true })
  allow_any_instance_of(KycVerify).to receive(:download_ckyc_response).and_return(sample_ckyc_download_response)
  visit(investor_kycs_path)
  # sleep(2)
  click_on("New KYC")
  click_on("Individual")
  # sleep(2)
  class_name = "individual_kyc" # @investor_kyc.type_from_kyc_type.underscore
  select(@investor.investor_name, from: "#{class_name}_investor_id")
  fill_in("#{class_name}_birth_date", with: Time.zone.today - 20.years)
  fill_in("#{class_name}_PAN", with: "PANNUMBER1")
  click_on("Next")
  # sleep(4)
end

Then('I should see ckyc and kra data comparison page') do
  expect(page).to have_content("CKYC")
  expect(page).to have_content("KRA")
end

Then('I select one and see the edit page and save') do
  click_on("Select CKYC Data")
  # sleep(4) #image saving may take time
  click_on("Next")
  # sleep(1)
  click_on("Next")
  # sleep(1)
  click_on("Save")
  # sleep(3)
  expect(page).to have_content("Investor kyc was successfully saved")
end

Given('there are {string} investors') do |count|
  (0..(count.to_i - 1)).each do
    e = FactoryBot.create(:entity, entity_type: "Investor")
    FactoryBot.create(:investor, entity: e)
  end
end

# Flash messages DocumentsController redirects with once an eSign button's request has finished.
# Each button_to submits through Turbo, so click_on returns while the request is still running;
# the jobs behind it run inline inside that request, so its flash means the DB is up to date.
# The failure messages are included on purpose: the fixed sleeps these replace never failed a
# step on their own, so a refused send still fails at the step's real assertion, as before.
ESIGN_SENT_FLASH    = /was queued for eSignature|was NOT sent for eSignature|cannot be sent for eSignature/
ESIGN_UPDATES_FLASH = "Fetching Updates for eSignatures".freeze
ESIGN_CANCEL_FLASH  = /eSignature\(s\) was cancelled|Error cancelling eSignature|eSignature\(s\) cannot be cancelled/

# Waits for an eSign request's redirect flash instead of a fixed sleep
def wait_for_esign_flash(message)
  expect(page).to have_content(message, wait: 20)
end

def cancel_api_success_response
  OpenStruct.new(success?: true)
end

def sample_docusign_esign_init_response
  { envelope_id: SecureRandom.uuid }
end

def sample_doc_esign_init_response
  OpenStruct.new(success?: true,
                 body:
  {
    id: "DID2312191801389959UDGNBWGRGCSC1",
    is_agreement: true,
    agreement_type: "outbound",
    agreement_status: "requested",
    file_name: "Test.pdf",
    created_at: "2021-01-04 22:23:33",
    self_signed: false,
    self_sign_type: "aadhaar",
    no_of_pages: 3,
    signing_parties: [
      {
        name: nil,
        status: "requested",
        type: "self",
        signature_type: "aadhaar",
        identifier: "shrikantgour018@gmail.com",
        reason: nil,
        expire_on: "2021-01-14 23:59:59"
      },
      {
        name: nil,
        status: "requested",
        type: "self",
        signature_type: "aadhaar",
        identifier: "aseemak56@yahoo.com",
        reason: nil,
        expire_on: "2021-01-14 23:59:59"
      }
    ],
    sign_request_details: {
      name: "Caphive",
      requested_on: "2021-01-04 22:23:35",
      expire_on: "2021-01-14 23:59:59",
      identifier: "support@cahive.com",
      requester_type: "org"
    },
    channel: "api",
    other_doc_details: {
      web_hook_available: true
    },
    access_token: {
      created_at: "2023-01-06 12:25:32",
      id: "GWT2301061225322132HSJY268JM2MD6",
      entity_id: "DID210104222331448SRAQT22GMIB33B",
      valid_till: "2023-01-06 13:25:32"
    },
    attached_estamp_details: {}
  }.to_json)
end

def download_response
  OpenStruct.new(body: Document.last.file.download.read, success?: true)
end

def docusign_download_response
  Document.last.file.download
end

def retrieve_signed_response
  OpenStruct.new(body: { "id" => "DID2312191801389959UDGNBWGRGCSC1", "is_agreement" => true, "agreement_type" => "outbound", "agreement_status" => "requested", "file_name" => "Commitment with Demo Fund", "updated_at" => "2023-12-19 18:01:39", "created_at" => "2023-12-19 18:01:39", "self_signed" => false, "self_sign_type" => "aadhaar", "no_of_pages" => 10, "signing_parties" => [{ "name" => "RON RON", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }], "sign_request_details" => { "name" => "Caphive", "requested_on" => "2023-12-19 18:01:40", "expire_on" => "2023-12-30 00:00:00", "identifier" => "support@caphive.com", "requester_type" => "org" }, "channel" => "api", "other_doc_details" => { "web_hook_available" => true }, "attached_estamp_details" => {} }.to_json,
                 success?: true,
                 signing_parties: [{ "name" => "RON RON", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }])
end

def retrieve_signed_response_signed
  OpenStruct.new(body: { "id" => "DID2312191801389959UDGNBWGRGCSC1", "is_agreement" => true, "agreement_type" => "outbound", "agreement_status" => "requested", "file_name" => "Commitment with Demo Fund", "updated_at" => "2023-12-19 18:01:39", "created_at" => "2023-12-19 18:01:39", "self_signed" => false, "self_sign_type" => "aadhaar", "no_of_pages" => 10, "signing_parties" => [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }], "sign_request_details" => { "name" => "Caphive", "requested_on" => "2023-12-19 18:01:40", "expire_on" => "2023-12-30 00:00:00", "identifier" => "support@caphive.com", "requester_type" => "org" }, "channel" => "api", "other_doc_details" => { "web_hook_available" => true }, "attached_estamp_details" => {} }.to_json,
                 success?: true,
                 signing_parties: [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }])
end

def retrieve_signed_response_first_signed
  OpenStruct.new(body: { "id" => "DID2312191801389959UDGNBWGRGCSC1", "is_agreement" => true, "agreement_type" => "outbound", "agreement_status" => "requested", "file_name" => "Commitment with Demo Fund", "updated_at" => "2023-12-19 18:01:39", "created_at" => "2023-12-19 18:01:39", "self_signed" => false, "self_sign_type" => "aadhaar", "no_of_pages" => 10, "signing_parties" => [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }], "sign_request_details" => { "name" => "Caphive", "requested_on" => "2023-12-19 18:01:40", "expire_on" => "2023-12-30 00:00:00", "identifier" => "support@caphive.com", "requester_type" => "org" }, "channel" => "api", "other_doc_details" => { "web_hook_available" => true }, "attached_estamp_details" => {} }.to_json,
                 success?: true,
                 signing_parties: [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }])
end

def docusign_retrieve_signed_response_first_signed
  OpenStruct.new(body: { "id" => "DID2312191801389959UDGNBWGRGCSC1", "is_agreement" => true, "agreement_type" => "outbound", "agreement_status" => "requested", "file_name" => "Commitment with Demo Fund", "updated_at" => "2023-12-19 18:01:39", "created_at" => "2023-12-19 18:01:39", "self_signed" => false, "self_sign_type" => "aadhaar", "no_of_pages" => 10, "signing_parties" => [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }], "sign_request_details" => { "name" => "Caphive", "requested_on" => "2023-12-19 18:01:40", "expire_on" => "2023-12-30 00:00:00", "identifier" => "support@caphive.com", "requester_type" => "org" }, "channel" => "api", "other_doc_details" => { "web_hook_available" => true }, "attached_estamp_details" => {} }.to_json,
                 success?: true,
                 signing_parties: [{ "name" => "RON RON", "status" => "signed", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "shrikantgour018@gmail.com", "expire_on" => "2023-12-30 00:00:00" }, { "name" => "Charley Emmerich1", "status" => "requested", "updated_at" => "2023-12-19 18:01:39", "type" => "self", "signature_type" => "electronic", "signature_mode" => "slate", "identifier" => "aseemak56@yahoo.com", "expire_on" => "2023-12-30 00:00:00" }])
end

def hit_signature_progress(payload)
  url = URI.parse("#{Capybara.app_host}/documents/signature_progress")
  http = Net::HTTP.new(url.host, url.port)

  # Create a request
  request = Net::HTTP::Post.new(url.path,
                                { 'Content-Type' => 'application/json', 'Accept' => 'application/json' })
  request.body = payload
  response = http.request(request)
  puts response.body
  response
end

def digio_callback_first_signed
  { entities: ["document"], payload: { document: { updated_at: 1_703_164_607_000, sign_request_details: { identifier: "support@caphive.com", expire_on: 1_704_047_400_000, name: "Caphive", requested_on: 1_703_164_608_000, requester_type: "org" }, attached_estamp_details: {}, file_name: "commitment with Demo fund", agreement_status: "requested", id: "DID2312191801389959UDGNBWGRGCSC1", signing_parties: [{ has_dependents: nil, signature_mode: "slate", identifier: "shrikantgour018@gmail.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "shrikantgour018@gmail.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "signed" }, { has_dependents: nil, signature_mode: "slate", identifier: "aseemak56@yahoo.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "aseemak56@yahoo.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "requested" }], others: { last_signed_by: "shrikantgour018@gmail.com", has_all_signed: false } } }, created_at: 1_703_164_687_000, id: "WHN2312211848066346G2QY1F19GZC15", event: "doc.signed" }.to_json
end

def digio_callback_second_signed
  { entities: ["document"], payload: { document: { updated_at: 1_703_164_607_000, sign_request_details: { identifier: "support@caphive.com", expire_on: 1_704_047_400_000, name: "Caphive", requested_on: 1_703_164_608_000, requester_type: "org" }, attached_estamp_details: {}, file_name: "commitment with Demo fund", agreement_status: "requested", id: "DID2312191801389959UDGNBWGRGCSC1", signing_parties: [{ has_dependents: nil, signature_mode: "slate", identifier: "shrikantgour018@gmail.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "shrikantgour018@gmail.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "requested" }, { has_dependents: nil, signature_mode: "slate", identifier: "aseemak56@yahoo.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "aseemak56@yahoo.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "signed" }], others: { last_signed_by: "aseemak56@yahoo.com", has_all_signed: false } } }, created_at: 1_703_164_687_000, id: "WHN2312211848066346G2QY1F19GZC15", event: "doc.signed" }.to_json
end

def digio_callback_both_signed
  { entities: ["document"], payload: { document: { updated_at: 1_703_164_607_000, sign_request_details: { identifier: "support@caphive.com", expire_on: 1_704_047_400_000, name: "Caphive", requested_on: 1_703_164_608_000, requester_type: "org" }, attached_estamp_details: {}, file_name: "commitment with Demo fund", agreement_status: "requested", id: "DID2312191801389959UDGNBWGRGCSC1", signing_parties: [{ has_dependents: nil, signature_mode: "slate", identifier: "shrikantgour018@gmail.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "shrikantgour018@gmail.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "signed" }, { has_dependents: nil, signature_mode: "slate", identifier: "aseemak56@yahoo.com", reason: nil, type: "self", aadhaar_mode: nil, signature_type: "electronic", signing_index: nil, updated_at: 1_703_164_607_000, sign_coordinates: nil, expire_on: 1_704_047_400_000, signature_verification_response: nil, name: "aseemak56@yahoo.com", skip_primary_sign: nil, pki_signature_details: nil, dependents: nil, next_dependent: nil, review_comment: nil, status: "requested" }], others: { last_signed_by: "shrikantgour018@gmail.com", has_all_signed: true } } }, created_at: 1_703_164_687_000, id: "WHN2312211848066346G2QY1F19GZC15", event: "doc.signed" }.to_json
end

Given('the fund has a KYC template {string}') do |_string|
  pending # Write code here that turns the phrase above into concrete actions
end

Given('we Generate KYC template for the first KYC') do
  pending # Write code here that turns the phrase above into concrete actions
end

# sample_ckyc_search_response lives in kyc/kyc_data.rb (a JSON string): a second top-level copy here
# returned a Hash and, loading later, broke JSON.parse in "an entity with a fund and an investor exists".

def sample_err_response
  {
    success: false,
    error_message: "{Error Message}"
  }
end

def sample_ckyc_download_response
  images = { "PHOTO" => "public/img/logo_big.png", "PAN" => "public/img/whatsappQR.png",
             "AADHAAR" => "public/img/logo_trans.png", "SIGNATURE" => "public/img/logo_trans.old.png" }
  ckyc_v1_download_answer(first_name: Faker::Name.first_name, last_name: Faker::Name.last_name, pan: "ABCDE1234F")
    .merge(image_details: images.map { |type, file| { reference_id: nil, type:, data: Base64.strict_encode64(File.binread(file)), extension: "png" } })
    .deep_stringify_keys
end

def sample_kra_pan_data
  {
    result: "FOUND",
    pan_number: Faker::Number.number(digits: 10),
    name: Faker::Name.name,
    status: "KRA Verified",
    status_date: "29-04-2017 16:16:45",
    entry_date: "12-04-2017 12:30:16",
    modification_date: "",
    kyc_mode: "Normal KYC",
    deactivate_remarks: "",
    update_remarks: "",
    ipv_flag: "Y",
    pan_details: {
      pan_number: Faker::Number.number(digits: 10), dob: "05/07/1990", gender: "M", name: Faker::Name.name, father_name: Faker::Name.name, correspondence_address1: "", correspondence_address2: "", correspondence_address3: "JAITARAN", correspondence_city: "PALI", correspondence_pincode: "306302", correspondence_state: "Rajasthan", correspondence_country: "India", correspondence_address_proof: "Id Type", correspondence_address_proof_ref: "Id Number", correspondence_address_proof_date: "",
      mobile_number: Faker::Number.number(digits: 10),
      email_address: Faker::Internet.email, permanent_address1: "", permanent_address2: "", permanent_address3: "JAITARAN", permanent_city: "PALI", permanent_pincode: "306302", permanent_state: "Rajasthan", permanent_country: "India", permanent_address_proof: "Id type", permanent_address_proof_ref: "Id Number", permanent_address_proof_date: "", income: "> 25 LAC", occupation: "PRIVATE SECTOR SERVICE", political_connection: "NA", resident_status: "R", nationality: "Indian", ipv_date: "29/03/2017"
    }
  }
end

Then('the aml report should be generated for the investor kyc') do
  AmlReport.first.should_not be_nil
end

Given('I filter the kycs by {string}') do |args|
end

def docusign_envelope_api
  OpenStruct.new(api_client: "")
end

def docusign_envelope_recipients_api(recipient_statuses, emails, envelope_status = "sent")
  OpenStruct.new(signers: docusign_list_recipients(recipient_statuses, emails), get_envelope: docusign_get_envelope(envelope_status))
end

def docusign_list_recipients(statuses, emails)
  statuses.zip(emails).map do |status, email|
    OpenStruct.new(status: status, email: email)
  end
end

def docusign_get_envelope(status = "sent")
  OpenStruct.new(envelope: "Sample envelope", status: status)
end

def cancel_docusign_api_response
  OpenStruct.new(envelope: "")
end

