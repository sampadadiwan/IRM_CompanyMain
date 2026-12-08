Given('the CKYC version setting is {string}') do |value|
  value.empty? ? ENV.delete("CKYC_VERSION") : ENV["CKYC_VERSION"] = value
end

Given('the server runs in the India region') do
  ENV["AWS_REGION"] = "ap-south-1"
end

Given('the CKYC registry has one record for the PAN') do
  fake_ckyc_search_and_otp
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, ckyc_download_success)
end

Given('the CKYC registry has no record for the PAN') do
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer({ success: false, error_message: "No record found" }, code: 400))
end

Given('the CKYC registry search answers {}') do |description|
  fake_registry(:search_ckyc, :api_search_ckyc, kra_answer(description))
end

Given('the CKYC 2.0 lookup is watched') do
  allow(Ckyc::Lookup).to receive(:new).and_call_original
end

Then('the CKYC 2.0 lookup was not used') do
  expect(Ckyc::Lookup).not_to have_received(:new)
end

Then('the CKYC registry was searched {int} time(s)') do |count|
  expect(registry_calls[:api_search_ckyc]).to eq(count)
end

Then('the CKYC data status is {string}') do |status|
  expect(ckyc_row.reload.status).to eq(status)
end

Then("the CKYC data's mobile is {string}") do |phone|
  expect(ckyc_row.reload.phone).to eq(phone)
end

Then('the KYC has no KRA data') do
  expect(@ckyc_kra_kyc.kyc_datas.kra.exists?).to be(false)
end

Then("the CKYC data's call log has {int} requests and {int} answers") do |requests, answers|
  row = ckyc_row.reload
  expect(row.request_data.size).to eq(requests)
  expect(row.response_data.size).to eq(answers)
end

Then('the new KYC form has no mobile number field') do
  expect(page).to have_no_field("individual_kyc_phone")
end

Then('the new KYC form has a mobile number field') do
  expect(page).to have_field("individual_kyc_phone")
end

Then('the OTP screen names the mobile {string}') do |masked|
  expect(page).to have_content("registered mobile #{masked}")
end

Given('the KYC has CKYC data left by CKYC 2.0') do
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "ckyc", PAN: @ckyc_kra_kyc.PAN, api_version: 2)
end

When('I fetch that CKYC data again with mobile {string}') do |phone|
  visit edit_kyc_data_path(ckyc_row)
  fill_in "kyc_data_phone", with: phone
  click_on "Save"
end

When('I add new CKYC data for the KYC with PAN {string} and mobile {string}') do |pan, phone|
  visit new_kyc_data_path('kyc_data[investor_kyc_id]': @ckyc_kra_kyc.id, 'kyc_data[source]': "ckyc")
  fill_in "kyc_data_PAN", with: pan
  fill_in "kyc_data_phone", with: phone
  click_on "Save"
end

Then('the CKYC data is on CKYC 1.0') do
  expect(ckyc_row.reload.api_version.to_i).to eq(1)
end

Given('I am signed in as a CapHive super user') do
  sr_sign_in(ckyc_super_user("Arjun"))
end

When('I start the CKYC lookup of the KYC with mobile {string}') do |phone|
  CkycKraService.new.fetch_ckyc_data(@c7_kyc, phone:, create: true)
  sr_request(:get, fetch_ckyc_data_investor_kyc_path(@c7_kyc))
end

When('I open the admin menu') do
  sr_request(:get, "/admin")
end

Then('the admin menu lists {string}') do |label|
  expect(page).to have_css("nav, aside, .sidebar, body", text: /#{Regexp.escape(label)}/i)
end

Then('the admin menu does not list {string}') do |label|
  expect(page.text).not_to match(/#{Regexp.escape(label)}/i)
end

When("I open my firm's KYC page") do
  sr_request(:get, investor_kyc_path(@c7_kyc))
end

When("my firm's KYC is saved again") do
  @c7_kyc.reload.save!
end

Then('the KYC has no CKYC identity') do
  expect(@c7_kyc.reload.ckyc_identity_id).to be_nil
  expect(CkycIdentity.exists?(entity_id: @entity.id)).to be(false)
end

When('I open the KYC list') do
  sr_request(:get, investor_kycs_path)
end

When('I open the KYC list filtered to {string}') do |status|
  sr_request(:get, investor_kycs_path(filter: true, q: { ckyc_status_eq: status }))
end

Given('my firm has another user {string}') do |first_name|
  @other_user = FactoryBot.create(:user, entity: @entity, first_name:)
end

When('I save that user with the CKYC officer designation {string}') do |designation|
  sr_request(:get, edit_user_path(@other_user))
  @officer_form_body = @sr_body
  sr_request(:patch, user_path(@other_user), { user: { first_name: @other_user.first_name, ckyc_officer_designation: designation,
                                                       properties: { ckyc_officer_emp_code: "E-17" } } })
end

Then('the user form had no CKYC officer fields') do
  expect(@officer_form_body).not_to include("CKYC verifying officer")
  expect(@officer_form_body).not_to include(User::CKYC_OFFICER_TAG)
end

Then('that user has no CKYC officer details') do
  expect(@other_user.reload.json_fields.to_h.keys & User::CKYC_OFFICER_KEYS).to be_empty
end

When('a CKYC consent form of the KYC is signed') do
  allow(Ckyc::ConsentDocuments).to receive(:signed).and_call_original
  form = Document.create!(entity: @entity, name: "CKYC consent form", owner: @c7_kyc, owner_tag: Ckyc::ConsentDocuments::GENERATED_TAG,
                          user: @user, folder: @c7_kyc.document_folder, file: File.new("public/sample_uploads/Offer_1_SPA.pdf", "r"))
  form.signature_completed("public/sample_uploads/Offer_1_SPA.pdf")
end

Then('the CKYC consent download was not started') do
  expect(Ckyc::ConsentDocuments).not_to have_received(:signed)
end

Given('the KYC has a CKYC 2.0 registration past its decision date') do
  identity = CkycIdentity.for(@c7_kyc)
  @c7_submission = CkycSubmission.create!(entity_id: @entity.id, ckyc_identity: identity, investor_kyc: @c7_kyc, kind: "registration",
                                          status: "awaiting_decision", submitted_by: @user, decision_deadline_on: 2.days.ago.to_date)
end

When('the CKYC 2.0 background jobs run') do
  CkycStatusPollJob.new.perform
  CkycCertificateExpiryJob.new.perform
  CkycDecisionExpiryJob.new.perform
  CkycSubmitJob.new.perform(@c7_submission&.id || 0)
end

Then('the CKYC 2.0 registration is still awaiting a decision') do
  expect(@c7_submission.reload.status).to eq("awaiting_decision")
end

When('CKYC is switched off and on again for the entity') do
  @entity.reload.permissions.unset(:enable_ckyc)
  @entity.save!
  @entity.permissions.set(:enable_ckyc)
  @ckyc_switch_saved = @entity.save
end

Then('the entity saves with CKYC on') do
  expect(@ckyc_switch_saved).to be(true), @entity.errors.full_messages.to_sentence
  expect(@entity.reload.permissions.enable_ckyc?).to be(true)
end

When("the entity's FI code is cleared") do
  @entity.entity_setting.update_columns(fi_code: nil)
  @entity.reload.permissions.unset(:enable_ckyc)
  @entity.save!
  @entity.permissions.set(:enable_ckyc)
  @ckyc_switch_saved = @entity.save
end

Then('the entity is not saved: {string}') do |message|
  expect(@ckyc_switch_saved).to be(false)
  expect(@entity.errors.full_messages.to_sentence).to include(message)
end

CKYC_2_ADDRESSES = {
  "ckyc details" => [:get, ->(w) { w.ckyc_details_investor_kyc_path(w.instance_variable_get(:@c7_kyc)) }],
  "update ckyc details" => [:patch, ->(w) { w.update_ckyc_details_investor_kyc_path(w.instance_variable_get(:@c7_kyc)) }],
  "ckyc register" => [:post, ->(w) { w.ckyc_register_investor_kyc_path(w.instance_variable_get(:@c7_kyc)) }],
  "ckyc update" => [:post, ->(w) { w.ckyc_update_investor_kyc_path(w.instance_variable_get(:@c7_kyc)) }],
  "ckyc districts" => [:get, ->(w) { w.ckyc_districts_investor_kycs_path(state: "MH") }],
  "ckyc consent" => [:get, ->(w) { w.ckyc_consent_kyc_data_path(w.instance_variable_get(:@c7_ckyc)) }],
  "send ckyc consent form" => [:post, ->(w) { w.send_ckyc_consent_form_kyc_data_path(w.instance_variable_get(:@c7_ckyc)) }],
  "use ckyc uploaded form" => [:post, ->(w) { w.use_ckyc_uploaded_form_kyc_data_path(w.instance_variable_get(:@c7_ckyc)) }],
  "ckyc face auth" => [:post, ->(w) { w.ckyc_face_auth_kyc_data_path(w.instance_variable_get(:@c7_ckyc)) }],
  "submission matches" => [:get, ->(w) { w.matches_ckyc_submission_path(w.instance_variable_get(:@c7_submission)) }],
  "submission decide" => [:post, ->(w) { w.decide_ckyc_submission_path(w.instance_variable_get(:@c7_submission)) }]
}.freeze

Given('the KYC has CKYC 2.0 records') do
  @c7_submission = CkycSubmission.create!(entity_id: @entity.id, ckyc_identity: CkycIdentity.for(@c7_kyc), investor_kyc: @c7_kyc,
                                          kind: "registration", status: "awaiting_decision", submitted_by: @user,
                                          decision_deadline_on: 10.days.from_now.to_date)
  @c7_connection = ckyc_fund_service(@entity)
end

When('I request the CKYC 2.0 address {string}') do |name|
  verb, path = CKYC_2_ADDRESSES.fetch(name)
  sr_request(verb, path.call(self))
end

When("I open the choose-a-record page of the KYC's CKYC data") do
  sr_request(:get, choose_ckyc_record_kyc_data_path(@c7_ckyc))
end

When("I open the CKYC OTP step of the KYC with mobile {string}") do |phone|
  sr_request(:get, fetch_ckyc_data_investor_kyc_path(@c7_kyc, phone:))
end

When('I open the CKYC step of the new KYC without a mobile') do
  visit fetch_ckyc_data_investor_kyc_path(InvestorKyc.order(:id).last)
end

Given('CKYC is enabled for the entity with the FI code {string}') do |fi_code|
  step "CKYC is enabled for the entity with a valid FI code"
  @entity.entity_setting.update!(fi_code:)
end

Given("Digio's CKYC service is faked") do
  %i[search_ckyc send_otp download_ckyc_response resend_ckyc_otp].each do |call|
    allow_any_instance_of(KycVerify).to receive(call).and_call_original
  end
  @digio_ckyc = DigioCkycV1Fake.new(CKYC_FUND_SERVICE_URL).install
end

Given("Digio's CKYC search finds {string} with mobile {string} and {string} with mobile {string}") do |first, first_mobile, second, second_mobile|
  records = [[first, first_mobile], [second, second_mobile]].map do |reference_id, mobile|
    ckyc_v1_record(reference_id:, mobile:, number: "XXXXXXXXXX#{reference_id.last(4)}")
  end
  @digio_ckyc.answer("search", ckyc_v1_search_answer(*records))
end

Given("Digio's CKYC {word} answers {string}") do |call, text|
  @digio_ckyc.answer(call, ckyc_v1_refusal(text))
end

Given("Digio's CKYC search answers HTTP 400 {string}") do |text|
  @digio_ckyc.answer("search", { details: "EXE1546CEE2E01458399", code: "BAD_REQUEST", message: text }, status: 400)
end

Then("Digio's CKYC {word} was asked with:") do |call, expected|
  sent = call == "resend" ? @digio_ckyc.bodies("download").select { |body| body["otp"].to_s.empty? } : @digio_ckyc.bodies(call)
  sent = sent.reject { |body| body["otp"].to_s.empty? } if call == "download"
  expect(sent.last).to eq(JSON.parse(expected.gsub("<kyc>", @ckyc_kra_kyc.id.to_s)))
end

Then("Digio's CKYC get_otp asked for the record {string}") do |reference_id|
  expect(@digio_ckyc.bodies("get_otp").pluck("ckyc_id")).to eq([reference_id])
end

Then('the CKYC records offered are {string} and {string}') do |first, second|
  expect(all("input[name='ckyc_reference_id']").map(&:value)).to eq([first, second])
end

Then("the CKYC data page shows the record's photo") do
  visit kyc_data_path(ckyc_row)
  expect(page).to have_css("img[src^='data:image/jpeg;base64,iVBOR']", visible: :all)
end

Then('the OTP screen is still shown') do
  expect(page).to have_field("otp")
  expect(page).to have_button("Submit")
end

Then('the CKYC data has no pending OTP') do
  expect(ckyc_row.reload.pending_otp_request_id).to be_nil
end

Then('Digio was asked for {int} new OTP(s)') do |count|
  expect(@digio_ckyc.bodies("get_otp").size).to eq(count)
end

Then('Digio was asked for {int} resend(s)') do |count|
  expect(@digio_ckyc.otp_requests - @digio_ckyc.bodies("get_otp").size).to eq(count)
end

Given('the investor has a company KYC {string} with PAN {string}') do |name, pan|
  kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "non_individual", full_name: name,
                                        PAN: pan, verified: false)
  kyc.type = kyc.type_from_kyc_type
  kyc.save!(validate: false)
  @ckyc_kra_kyc = InvestorKyc.find(kyc.id)
end

When('I open the CKYC step of that KYC') do
  visit fetch_ckyc_data_investor_kyc_path(@ckyc_kra_kyc)
end

Then("Digio's CKYC service was not called") do
  expect(@digio_ckyc.calls).to be_empty
end

Then('the KYC has no CKYC data') do
  expect(@ckyc_kra_kyc.kyc_datas.ckyc).to be_empty
end

When('the CKYC registry is searched for the KYC') do
  row = CkycKraService.new.fetch_ckyc_data(@ckyc_kra_kyc, phone: "9820012345", create: true)
  KycVerify.new.search_ckyc(row)
end

Then("Digio's CKYC search went to {string} with the fund's API login") do |url|
  call = @digio_ckyc.calls.sole
  expect(call.url).to eq(url)
  expect(call.authorization).to eq("Basic #{Base64.strict_encode64('fund-app:fund-secret')}")
end

Given("the fund's CKYC connection is {string}") do |state|
  connection = @entity.ckyc_connection
  state == "missing" ? connection.destroy! : connection.update_columns(status: state)
end

Then('Digio was called only at its CKYC search, get_otp and download addresses') do
  expect(@digio_ckyc.calls.map(&:op).uniq).to contain_exactly("search", "get_otp", "download")
  documented = %w[search get_otp download].map { |call| "#{CKYC_FUND_SERVICE_URL}/digio-ckyc/v4/client/kyc/ckyc/#{call}" }
  expect(@digio_ckyc.calls.map(&:url) - documented).to be_empty
  expect(@digio_ckyc.otp_requests - @digio_ckyc.bodies("get_otp").size).to eq(1)
end

Given('the KYC has a CKYC 2.0 download for {string}') do |name|
  answer = JSON.parse(CkycFake::FIXTURES.join("download_individual.json").read)
  answer["personal_details"]["full_name"] = name
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "ckyc", PAN: @ckyc_kra_kyc.PAN, api_version: 2,
                  status: "Success", response: answer)
end

When("I open the KYC's CKYC data page") do
  visit kyc_data_path(ckyc_row)
end

Given('request paths are recorded') do
  paths = @recorded_request_paths = []
  @request_path_subscriber = ActiveSupport::Notifications.subscribe("start_processing.action_controller") do |*, payload|
    paths << payload[:path]
  end
end

After do
  ActiveSupport::Notifications.unsubscribe(@request_path_subscriber) if @request_path_subscriber
end

Then('no recorded request path contains {string}') do |phone|
  expect(@recorded_request_paths).to include(a_string_matching(/fetch_ckyc_data/))
  expect(@recorded_request_paths.grep(/#{phone}/o)).to be_empty
  expect(page.current_url).not_to include(phone)
end

Then("Digio's CKYC get_otp was sent the mobile {string}") do |phone|
  expect(@digio_ckyc.bodies("get_otp").map { |body| body.dig("auth_values", 0, "auth_factor_value") }).to eq([phone])
end

Then('Digio was asked for {int} search(es)') do |count|
  expect(@digio_ckyc.bodies("search").size).to eq(count)
end

Then('Digio was asked for {int} download(s)') do |count|
  expect(@digio_ckyc.downloads.size).to eq(count)
end

Then('the {string} button is guarded against a second submit') do |label|
  expect(find_button(label)).to have_xpath("ancestor::form[contains(concat(' ', @data-controller, ' '), ' submit-once ')]")
end

When('I double-click Submit with the OTP {string}') do |otp|
  fill_in "otp", with: otp
  step 'I double-click the "Submit" button'
end

Then("the CKYC certificate email says {string}") do |text|
  mail = ActionMailer::Base.deliveries.rfind { |m| m.subject.to_s.start_with?("CKYC ") && m.subject.to_s.include?("certificate") }
  expect(mail).to be_present
  expect(mail.html_part ? mail.html_part.body.decoded : mail.body.decoded).to include(text)
end
