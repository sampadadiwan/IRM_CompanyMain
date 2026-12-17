module KraRegisteredPrefillHelpers
  def store_registered_kra_answer(updated_at)
    answer = Kra::Cvl::Translator.record(status: "102", data: CvlKraFake.kyc_data(pan: @ckyc_kra_kyc.PAN, APP_STATUS: "02"))
    row = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true)
    row.update!(status: "Failed", response: JSON.parse(answer.to_json))
    row.update_columns(updated_at:)
  end

  def expect_nothing_to_copy
    row = kra_row.reload
    expect([row.full_name, row.perm_address, row.corr_address, row.email, row.phone_from_response].compact).to be_empty
    visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc))
    expect(page).to have_no_button("Use selected")
    expect(page).to have_no_css("[data-testid=kra-registered-badge]")
  end
end
World(KraRegisteredPrefillHelpers)

Given('KRA lookups run for real') do
  allow_any_instance_of(KycVerify).to receive(:get_kra_pan_response).and_call_original
end

Given('CVL holds a record with status {string}') do |status|
  cvl_kra.holds(status, APP_STATUS: status[1, 2])
end

Given(/^the KYC has a Registered KRA answer stored (\d+) (minutes|hours|days) ago$/) do |amount, unit|
  store_registered_kra_answer(amount.to_i.public_send(unit).ago)
end

Given('CVL does not answer the inquiry') do
  cvl_kra.answer("GetPanStatus", timeout: true)
end

Given('the KRA log lines are being collected') do
  @kra_log_lines = []
  lines = @kra_log_lines
  %i[info warn error].each do |level|
    allow(Rails.logger).to receive(level).and_wrap_original do |original, *args, &block|
      lines << args.first.to_s if args.first
      original.call(*args, &block)
    end
  end
end

When('an API caller requests a KRA lookup for the KYC') do
  token = Devise::Api::Token.create!(resource_owner: @user, access_token: Devise::Api::Token.generate_uniq_access_token(@user),
                                     refresh_token: Devise::Api::Token.generate_uniq_refresh_token(@user), expires_in: 1.day.to_i)
  @kra_api = ApiJsonClient.new
  @kra_api.access_token = token.access_token
  @kra_api.call(:post, "/kyc_datas.json",
                { kyc_data: { investor_kyc_id: @ckyc_kra_kyc.id, entity_id: @entity.id, source: "kra",
                              PAN: @ckyc_kra_kyc.PAN, birth_date: @ckyc_kra_kyc.birth_date.to_date.to_s } }.to_json)
end

Then('the API answers {int} {string} mentioning {string}') do |code, outcome, text|
  expect(@kra_api.last_response.status).to eq(code)
  expect(@kra_api.json).to include("status" => outcome, "message" => a_string_including(text))
end

Then('the KRA field review marks the KRA column {string}') do |text|
  header = find("[data-testid=field-review] thead th", text: /\AKRA/)
  expect(header).to have_css("[data-testid=kra-registered-badge]", text:)
end

Then('the CKYC column of the field review is not marked') do
  header = find("[data-testid=field-review] thead th", text: /\ACKYC/)
  expect(header).to have_no_css("[data-testid=kra-registered-badge]")
end

Then('the KRA status badge reads {string}') do |text|
  expect(page).to have_css("[data-testid=kra-registered-badge]", text:)
  expect(page).to have_no_css("span.badge", text: "Failed")
end

Then('nothing on the page says {string}') do |text|
  expect(page).to have_no_content(text)
  expect(page).to have_no_css("[data-testid=kra-registered-badge]")
end

Then('the KRA log names status {string} and code {string}, without {string} or the PAN') do |status, code, text|
  line = @kra_log_lines.find { |logged| logged.start_with?("KRA record not validated") }
  expect(line).to eq("KRA record not validated: kyc_data_id=#{kra_row.id} status=#{status} code=#{code}")
  expect(line).not_to include(@ckyc_kra_kyc.PAN)
  expect(@kra_log_lines.grep(/#{Regexp.escape(text)}/)).to be_empty
end

Then('a KRA record with status {string} offers nothing to copy') do |status|
  cvl_kra.holds(status, APP_STATUS: status[1, 2])
  fresh_kra_lookup
  expect(kra_row.reload.status).to eq("Failed")
  expect_nothing_to_copy
end

Then('a stored Digio KRA record with code {string} offers nothing to copy') do |code|
  KycData.kra.where(investor_kyc_id: @ckyc_kra_kyc.id).delete_all
  row = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true)
  row.update!(status: "Failed", response: { "personal_information" => { "pan_number" => @ckyc_kra_kyc.PAN, "name" => "RAHUL K MEHTA" },
                                            "kyc_information" => { "status" => "Registered", "status_code" => code } })
  expect_nothing_to_copy
end

Then("the KYC's CKYC registration details take nothing from KRA") do
  expect(kra_row.reload).to be_usable_response
  details = Ckyc::RegistrationDetails.for(@ckyc_kra_kyc.reload)
  values = details.send(:kra_values)
  expect(values).to eq({})
  expect([details.perm_line1, details.curr_line1, details.email, details.mobile]).not_to include("12 Lake View", "RAHUL@EXAMPLE.COM", "9820012345")
end
