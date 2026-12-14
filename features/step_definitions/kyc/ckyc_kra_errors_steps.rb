# Steps for features/kyc/ckyc_kra_errors.feature.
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
  def registry_bodies
    @registry_bodies ||= Hash.new { |bodies, api_method| bodies[api_method] = [] }
  end

  def fake_registry(public_method, api_method, answer)
    allow_any_instance_of(KycVerify).to receive(public_method).and_call_original
    allow_any_instance_of(KycVerify).to receive(:resend_ckyc_otp).and_call_original if public_method == :download_ckyc_response
    calls = registry_calls
    bodies = registry_bodies
    allow_any_instance_of(KycVerify).to receive(api_method) do |_verify, body|
      calls[api_method] += 1
      bodies[api_method] << body
      next json_answer(ckyc_v1_resent_answer) if api_method == :api_download_ckyc_response && body[:otp].to_s.empty?

      answer.is_a?(Proc) ? answer.call : answer
    end
  end

  def otp_requests_made
    resends = registry_bodies[:api_download_ckyc_response].count { |body| body[:otp].to_s.empty? }
    registry_calls[:api_send_otp] + resends + (@digio_ckyc ? @digio_ckyc.otp_requests : 0)
  end

  def json_answer(hash, code: 200)
    FakeHttpResponse.new(code, hash.to_json)
  end

  def kra_answer(description)
    case description
    when "with a timeout" then -> { raise Net::ReadTimeout }
    when "with HTTP 502" then FakeHttpResponse.new(502, "<html>Bad gateway</html>")
    when "with a non-JSON body" then FakeHttpResponse.new(200, "not json")
    when /\Awith HTTP (\d+) and the message "(.+)"\z/
      json_answer({ code: "UPSTREAM_ERROR", message: Regexp.last_match(2) }, code: Regexp.last_match(1).to_i)
    when /\Athat the KYC is "(.+)" with code "(.+)"\z/
      json_answer({ kyc_information: { status: Regexp.last_match(1), status_code: Regexp.last_match(2) },
                    personal_information: { pan_number: "ABCDE1234F", name: "TEST INVESTOR" } })
    when /\Awith the error "(.+)"\z/ then json_answer({ error: Regexp.last_match(1) }, code: 400)
    else raise ArgumentError, "Unknown KRA answer: #{description}"
    end
  end

  def ckyc_download_success
    json_answer(ckyc_v1_download_answer(first_name: "Test", last_name: "Investor"))
  end

  # A happy CKYC registry for search + OTP; download is set per scenario
  def fake_ckyc_search_and_otp
    fake_registry(:search_ckyc, :api_search_ckyc, json_answer(ckyc_v1_search_answer))
    fake_registry(:send_otp, :api_send_otp, json_answer(ckyc_v1_otp_answer))
  end

  # CKYC 2.0 is faked over HTTP by CkycFake (features/support/ckyc_fake.rb, @ckyc-http)
  def ckyc_initiate_count
    ckyc_fake.calls_to(:initiate).size
  end

  def ckyc_row
    @ckyc_kra_kyc.kyc_datas.ckyc.last
  end

  def kra_row
    @ckyc_kra_kyc.kyc_datas.kra.last
  end

  # The fund user's path for a KYC, in the browser: New KYC → PAN and date of birth → Next, which saves the KYC
  # and asks KRA (the KRA result page). The KYC the flow saved becomes the scenario's KYC.
  def look_up_kyc_in_browser(pan: @ckyc_kra_kyc.PAN, birth_date: @ckyc_kra_kyc.birth_date, phone: nil)
    before = InvestorKyc.maximum(:id).to_i
    step "I navigate to the new individual KYC page"
    step %(I fill in kyc "PAN" with "#{pan}")
    step %(I fill in kyc "phone" with "#{phone}") if phone
    # the date of birth is asked only when KRA is on (CKYC 2.0 needs just the PAN)
    step %(I fill in kyc "birth_date" with "#{birth_date.strftime('%d/%m/%Y')}") if page.has_field?("individual_kyc_birth_date", wait: 0)
    form_path = current_path
    click_on "Next"
    expect(page).to have_no_current_path(form_path, wait: 30)
    @ckyc_kra_kyc = InvestorKyc.where("id > ?", before).order(:id).last || @ckyc_kra_kyc
  end

  # After Next on a new KYC: with KRA on, the lookup shows the KRA result first and the CKYC search waits behind
  # its Continue to CKYC button; with only CKYC on, Next goes straight to the CKYC search. The same rule as the
  # controller (InvestorKycsController, entity.permissions.enable_kra?), read from the firm's settings rather than
  # by looking for the button for 2 s: under load the KRA page came later, the click was skipped without a word
  # and the next step failed on the OTP page. The entity is read fresh - a scenario may switch KRA after the KYC
  # was loaded.
  def continue_to_ckyc_after_kra
    return unless Entity.find(@ckyc_kra_kyc.entity_id).permissions.enable_kra?

    # Waits the usual Capybara time for the KRA page. With no usable mobile the button is disabled ("Go back and
    # add it"), and those scenarios expect no click - so find it disabled or not, and click only an enabled one
    button = find_button("Continue to CKYC", disabled: :all)
    button.click unless button.disabled?
  end

  # On the OTP page of the scenario's KYC (a GET re-shows a pending OTP without sending another, E6)
  def on_ckyc_otp_page
    visit fetch_ckyc_data_investor_kyc_path(@ckyc_kra_kyc, phone: ckyc_row&.phone) unless page.has_field?("otp", wait: 5)
    expect(page).to have_field("otp")
  end

  # read in one browser call: live updates replace the alerts, and alerts read one by one can go stale
  def page_alert_text
    page.evaluate_script("Array.from(document.querySelectorAll('#page_alerts .alert')).map((a) => a.innerText).join(' ')").to_s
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
  look_up_kyc_in_browser
end

# A KYC saved before PANs were checked: the KRA step of the flow (where Next leads) must not send it
Given('the KYC has the stored PAN {string}') do |pan|
  @ckyc_kra_kyc.update_columns(PAN: pan)
end

When('I open the KRA step of the KYC') do
  visit download_kra_data_investor_kyc_path(@ckyc_kra_kyc)
end

# the reason is on the page (an alert, or the page's own explanation, e.g. the choose-a-record page)
Then('the fetch fails with {string}') do |text|
  expect(page).to have_content(text, wait: 30)
  expect(page).to have_no_css("#page_alerts #notice", text:)
end

# a notice (#notice: info or success) and no alert or warning (FlashAlertsHelper)
Then('the fetch succeeds') do
  expect(page).to have_css("#page_alerts #notice", wait: 30)
  expect(page).to have_no_css("#page_alerts #alert, #page_alerts #warning"), page_alert_text
end

Then('the KRA data status is {string}') do |status|
  expect(kra_row.reload.status).to eq(status)
end

Then('no exception text is shown to the user') do
  expect(page.text).not_to match(/Net::|ReadTimeout|JSON::|ParserError|HTTP \d{3}|undefined method/)
end

Then('the KRA registry was not called') do
  expect(registry_calls[:api_get_kra_pan_response]).to eq(0)
end

Given('the CKYC registry rejects the OTP request with {string}') do |error|
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer(ckyc_v1_search_answer))
  fake_registry(:send_otp, :api_send_otp, json_answer(ckyc_v1_refusal(error)))
end

Given('the CKYC registry rejects the download with {string}') do |error|
  fake_ckyc_search_and_otp
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, json_answer(ckyc_v1_refusal(error)))
  @ckyc_download_faked = true
end

When('I start a CKYC fetch with mobile {string}') do |phone|
  look_up_kyc_in_browser(phone:)
  continue_to_ckyc_after_kra
end

Given('a CKYC fetch has sent an OTP to {string}') do |phone|
  fake_ckyc_search_and_otp
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, ckyc_download_success) unless @ckyc_download_faked
  step %(I start a CKYC fetch with mobile "#{phone}")
  step "I should be on the OTP entry page"
end

# New KYC → Next (KRA) → Continue to CKYC: the CKYC search, which sends the OTP
When('I start a CKYC fetch') do
  look_up_kyc_in_browser
  continue_to_ckyc_after_kra
end

Given('a CKYC fetch has sent an OTP to the investor') do
  step "I start a CKYC fetch"
  step "I should be on the OTP entry page"
end

# The page's timer keeps Resend OTP disabled; the limits under test are the server's own (E7), so the resend is
# sent from the signed-in browser whatever the timer says
When('I ask for another OTP') do
  browser_submit :put, send_ckyc_otp_kyc_data_path(ckyc_row)
end

When('{int} minutes pass since the last OTP') do |minutes|
  ckyc_row.update_columns(otp_sent_at: minutes.minutes.ago)
  # CKYC 2.0 keeps the OTP limits on the person's identity (entity + PAN)
  ckyc_row.ckyc_identity&.update_columns(otp_sent_at: minutes.minutes.ago)
end

Then('the CKYC registry was asked for {int} OTP(s)') do |count|
  expect(otp_requests_made).to eq(count)
end

When('I download the CKYC data with OTP {string}') do |otp|
  on_ckyc_otp_page
  fill_in "otp", with: otp
  click_on "Submit"
end

Then('the CKYC data has {int} OTPs left') do |count|
  expect(ckyc_row.reload.remaining_otp_attempts).to eq(count)
end

Given('KRA data was fetched for the KYC') do
  fake_registry(:get_kra_pan_response, :api_get_kra_pan_response, kra_answer('that the KYC is "Validated" with code "007"'))
  step "I fetch KRA data for the KYC"
  step "the fetch succeeds"
end

# Corrected on the KRA data's own edit form ("Changing the PAN or date of birth clears the data fetched earlier")
When("the KRA data's date of birth is corrected") do
  @new_birth_date = kra_row.birth_date.to_date - 1.year
  visit edit_kyc_data_path(kra_row)
  fill_in "kyc_data_birth_date", with: @new_birth_date
  click_on "Fetch KRA data" # the KRA form's submit button (kra-lookup-phase-1 E16); CKYC's stays "Save"
  expect(page).to have_no_current_path(edit_kyc_data_path(kra_row), wait: 30)
end

Then('the KYC still has {int} KRA data row(s)') do |count|
  expect(@ckyc_kra_kyc.kyc_datas.kra.count).to eq(count)
end

# saving drops the answer fetched for the old date (KycData#reset_fetched_data) and asks KRA again with the new one
Then("the KRA data has the new date of birth") do
  expect(kra_row.reload.birth_date.to_date).to eq(@new_birth_date)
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
  look_up_kyc_in_browser(pan:, birth_date: Date.new(1994, 1, 1))
  @pan_kyc = @ckyc_kra_kyc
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
                  phone: "9820012345", status: "Success", external_identifier: "INHELN17011111",
                  response: ckyc_v1_download_answer(first_name: "Test", last_name: "Investor", pan: @ckyc_kra_kyc.PAN).deep_stringify_keys)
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

Given('the CKYC registry answers the OTP request with success but {string}') do |message|
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer(ckyc_v1_search_answer))
  fake_registry(:send_otp, :api_send_otp, json_answer({ success: true, message:, request_id: "76758144",
                                                        auth_type: "MOBILE_NO", auth_value: "9820012345" }))
end

Then('there is no OTP to enter') do
  expect(page).to have_no_field("otp")
  expect(ckyc_row.reload.pending_otp_request_id).to be_nil
end

Then('the CKYC data form shows this KYC and no list of KYCs') do
  kyc = @ckyc_kra_kyc.reload
  expect(page).to have_field("kyc_data_investor_kyc_name", disabled: true, with: kyc.full_name.presence || kyc.investor_name)
  expect(page).to have_no_select("kyc_data[investor_kyc_id]", disabled: :all)
  expect(page).to have_field("kyc_data[phone]")
end

Given('CKYC holds only the mobile {string} for the PAN') do |mobile|
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer(ckyc_v1_search_answer))
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, ckyc_download_success)
  allow_any_instance_of(KycVerify).to receive(:send_otp).and_call_original
  allow_any_instance_of(KycVerify).to receive(:api_send_otp) do |_verify, body|
    typed = body[:auth_values].first[:auth_factor_value]
    next json_answer(ckyc_v1_otp_answer(mobile:)) if typed == mobile

    json_answer({ success: true, message: "Download failed. Mobile number does not match that registered in the KYC record",
                  request_id: SecureRandom.hex(4), auth_type: "MOBILE_NO", auth_value: typed })
  end
end

Then('the CKYC data for PAN {string} is shown for the KYC') do |pan|
  expect(page).to have_current_path(compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @ckyc_kra_kyc.id), wait: 30)
  expect(page).to have_button("Select CKYC Data")
  expect(page).to have_no_content("No CKYC/KRA Data found")
  expect(@ckyc_kra_kyc.reload.PAN).to eq(pan)
end
