# Steps for features/misc/ckyc_kra_errors.feature.
# Digio is faked one level below KycVerify's public methods (its private api_* HTTP calls), so the
# parsing, timeouts -> RegistryUnavailable and request/response logging in KycVerify run for real.

module CkycKraErrorHelpers
  FakeHttpResponse = Struct.new(:code, :body)

  def ckyc_kra_svc
    @ckyc_kra_svc ||= CkycKraService.new
  end

  # Count of each api_* call actually made, so a scenario can say "the registry was not called"
  def registry_calls
    @registry_calls ||= Hash.new(0)
  end

  # Sends KycVerify#<public_method> through its real code and fakes the HTTP call underneath with
  # `answer` (a FakeHttpResponse, or a Proc that raises / returns one).
  def fake_registry(public_method, api_method, answer)
    allow_any_instance_of(KycVerify).to receive(public_method).and_call_original
    calls = registry_calls
    allow_any_instance_of(KycVerify).to receive(api_method) do |*|
      calls[api_method] += 1
      answer.is_a?(Proc) ? answer.call : answer
    end
  end

  def json_answer(hash, code: 200)
    FakeHttpResponse.new(code, hash.to_json)
  end

  def kra_answer(description)
    case description
    when "with a timeout" then -> { raise Net::ReadTimeout }
    when "with HTTP 502" then FakeHttpResponse.new(502, "<html>Bad gateway</html>")
    when "with a non-JSON body" then FakeHttpResponse.new(200, "not json")
    when /\Athat the KYC is "(.+)" with code "(.+)"\z/
      json_answer({ kyc_information: { status: Regexp.last_match(1), status_code: Regexp.last_match(2) },
                    personal_information: { pan_number: "ABCDE1234F", name: "TEST INVESTOR" } })
    when /\Awith the error "(.+)"\z/ then json_answer({ error: Regexp.last_match(1) }, code: 400)
    else raise ArgumentError, "Unknown KRA answer: #{description}"
    end
  end

  def ckyc_download_success
    json_answer({ success: true, download_response: { personal_details: { pan: "ABCDE1234F", full_name: "MR TEST INVESTOR", ckyc_reference_id: "REF1" } } })
  end

  # A happy CKYC registry for search + OTP; download is set per scenario
  def fake_ckyc_search_and_otp
    fake_registry(:search_ckyc, :api_search_ckyc, json_answer({ success: true, search_results: [{ ckyc_number: "10012345678901" }] }))
    fake_registry(:send_otp, :api_send_otp, json_answer({ success: true, message: "OTP has been sent to the registered mobile number XXXXXX2345", request_id: "req-1" }))
  end

  def ckyc_row
    @ckyc_kra_kyc.kyc_datas.ckyc.last
  end

  def kra_row
    @ckyc_kra_kyc.kyc_datas.kra.last
  end

  def remember_result(result)
    @ckyc_kra_ok, @ckyc_kra_msg, @ckyc_kra_request_id = result
  end
end
World(CkycKraErrorHelpers)

Given('the investor has an unverified KYC with PAN {string}') do |pan|
  @ckyc_kra_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   PAN: pan, birth_date: Date.new(1990, 5, 17), verified: false)
end

Given('the KRA registry answers {}') do |description|
  fake_registry(:get_kra_pan_response, :api_get_kra_pan_response, kra_answer(description))
end

When('I fetch KRA data for the KYC') do
  remember_result(ckyc_kra_svc.get_kra_data(ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true)))
end

When('I fetch KRA data for an invalid KRA data row') do
  row = @ckyc_kra_kyc.kyc_datas.new(entity: @entity, source: :kra, PAN: "NOT-A-PAN", birth_date: @ckyc_kra_kyc.birth_date)
  row.save
  remember_result(ckyc_kra_svc.get_kra_data(row))
end

Then('the fetch fails with {string}') do |text|
  expect(@ckyc_kra_ok).to be(false)
  expect(@ckyc_kra_msg).to include(text)
end

Then('the fetch succeeds') do
  expect(@ckyc_kra_ok).to be(true), "expected success, got: #{@ckyc_kra_msg}"
end

Then('the KRA data status is {string}') do |status|
  expect(kra_row.reload.status).to eq(status)
end

Then('no exception text is shown to the user') do
  expect(@ckyc_kra_msg).not_to match(/Net::|ReadTimeout|JSON::|ParserError|HTTP \d{3}|undefined method/)
end

Then('the KRA registry was not called') do
  expect(registry_calls[:api_get_kra_pan_response]).to eq(0)
end

Given('the CKYC registry rejects the OTP request with {string}') do |error|
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer({ success: true, search_results: [{ ckyc_number: "10012345678901" }] }))
  fake_registry(:send_otp, :api_send_otp, json_answer({ success: false, error_message: error }, code: 400))
end

Given('the CKYC registry rejects the download with {string}') do |error|
  fake_ckyc_search_and_otp
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, json_answer({ success: false, error_message: error }, code: 400))
  @ckyc_download_faked = true
end

When('I start a CKYC fetch with mobile {string}') do |phone|
  row = ckyc_kra_svc.fetch_ckyc_data(@ckyc_kra_kyc, phone:, create: true)
  remember_result(ckyc_kra_svc.search_ckyc_data_and_send_otp(row))
end

Given('a CKYC fetch has sent an OTP to {string}') do |phone|
  fake_ckyc_search_and_otp
  # A scenario that already chose the download answer ("rejects the download with ...") keeps it
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, ckyc_download_success) unless @ckyc_download_faked
  step %(I start a CKYC fetch with mobile "#{phone}")
  expect(@ckyc_kra_ok).to be(true), "the first OTP should have been sent, got: #{@ckyc_kra_msg}"
end

When('I ask for another OTP') do
  remember_result(ckyc_kra_svc.send_ckyc_otp(ckyc_row.reload))
end

When('{int} minutes pass since the last OTP') do |minutes|
  ckyc_row.update_columns(otp_sent_at: minutes.minutes.ago)
end

Then('the CKYC registry was asked for {int} OTP(s)') do |count|
  expect(registry_calls[:api_send_otp]).to eq(count)
end

When('I download the CKYC data with OTP {string}') do |otp|
  remember_result(ckyc_kra_svc.get_ckyc_data(otp, ckyc_row.reload, @ckyc_kra_request_id || "req-1"))
end

Then('the CKYC data has {int} OTPs left') do |count|
  expect(ckyc_row.reload.remaining_otp_attempts).to eq(count)
end

Given('KRA data was fetched for the KYC') do
  fake_registry(:get_kra_pan_response, :api_get_kra_pan_response, kra_answer('that the KYC is "Validated" with code "007"'))
  step "I fetch KRA data for the KYC"
  step "the fetch succeeds"
end

When("the KYC's date of birth is changed") do
  @ckyc_kra_kyc.update_columns(birth_date: @ckyc_kra_kyc.birth_date - 1.year)
  @ckyc_kra_kyc.reload
end

When('I prepare a KRA fetch for the KYC') do
  @prepared_row = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true)
  expect(ckyc_kra_svc.fetchable?(@prepared_row)).to be(true), @prepared_row.errors.full_messages.to_sentence
end

Then('the KYC still has {int} KRA data row(s)') do |count|
  expect(@ckyc_kra_kyc.kyc_datas.kra.count).to eq(count)
end

Then("the KRA data has the KYC's new date of birth and no answer") do
  row = kra_row.reload
  expect(row.birth_date.to_date).to eq(@ckyc_kra_kyc.birth_date.to_date)
  expect(row.response).to be_nil
  expect(row.status).to be_nil
end

Given('CKYC data was downloaded for the KYC') do
  step %(a CKYC fetch has sent an OTP to "9820012345")
  step %(I download the CKYC data with OTP "123456")
  step "the fetch succeeds"
  expect(ckyc_row.reload.external_identifier).to be_present
end

When("the CKYC data's PAN is changed to {string}") do |pan|
  ckyc_row.update!(PAN: pan)
end

Then('the CKYC data has no CKYC number and no answer') do
  row = ckyc_row.reload
  expect(row.external_identifier).to be_nil
  expect(row.response).to be_nil
end

When('a KYC is saved with PAN {string}') do |pan|
  @pan_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual", PAN: pan)
end

Then("that KYC's PAN is {string}") do |pan|
  expect(@pan_kyc.reload.PAN).to eq(pan)
end

Then('I should still be on the OTP screen') do
  expect(page).to have_field("otp")
  expect(page).to have_content("Resend OTP")
end

Given('the KYC has successful CKYC and KRA data') do
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "kra", PAN: @ckyc_kra_kyc.PAN,
                  birth_date: @ckyc_kra_kyc.birth_date, status: "Success",
                  response: { "kyc_information" => { "status" => "Validated", "status_code" => "007" },
                              "personal_information" => { "pan_number" => @ckyc_kra_kyc.PAN, "name" => "TEST INVESTOR" } })
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "ckyc", PAN: @ckyc_kra_kyc.PAN,
                  phone: "9820012345", status: "Success", external_identifier: "10012345678901",
                  response: { "success" => true, "download_response" => { "personal_details" => { "pan" => @ckyc_kra_kyc.PAN, "full_name" => "MR TEST INVESTOR" } } })
end

Given('the KYC is verified') do
  @ckyc_kra_kyc.update_columns(verified: true, submission_status: "verified")
end

When('I open the CKYC and KRA comparison for the KYC') do
  visit(compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @ckyc_kra_kyc.id))
end

Then('no KYC with PAN {string} was saved') do |pan|
  expect(InvestorKyc.where(PAN: pan)).not_to exist
end

Then('the KRA registry was called {int} time(s)') do |count|
  expect(registry_calls[:api_get_kra_pan_response]).to eq(count)
end

When('I open the edit page of the KYC sent to the investor') do
  visit(edit_investor_kyc_path(@investor_kyc)) # set by "I follow the KYC link from the email"
end

Then('I should not see the CKYC\/KRA lookup form') do
  expect(page).to have_no_button("Continue without CKYC/KRA")
end
