module KraDirectLookupHelpers
  CALL_LOG_TEXT = ["GetPanStatus", "SolicitPANDetailsFetchALLKRA", "Request Data", "Response Data", "request_data", "response_data"].freeze

  def fund_kra_connection
    KraConnection.find_by!(entity_id: @entity.id)
  end

  def cvl_fetches
    cvl_kra.calls_to("SolicitPANDetailsFetchALLKRA").map { |call| call.payload.dig("APP_REQ_ROOT", "APP_PAN_INQ") }
  end

  def digio_kra_calls
    registry_calls[:api_get_kra_pan_response]
  end

  def run_kra_lookup
    ckyc_kra_svc.get_kra_data(ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc.reload, create: true), force: true)
  end

  def expect_no_call_log_in_debug_page_or_json
    visit kyc_data_path(kra_row, debug: true)
    expect(page).to have_content("KRA")
    expect(page).to have_content("Source")
    KraDirectLookupHelpers::CALL_LOG_TEXT.each { |text| expect(page.html).not_to include(text) }
    expect(page.html).not_to include(cvl_kra.inquiry_name)

    visit kyc_data_path(kra_row, format: :json)
    expect(JSON.parse(page.source)).to include("id" => kra_row.id)
    KraDirectLookupHelpers::CALL_LOG_TEXT.each { |text| expect(page.source).not_to include(text) }
    expect(page.source).not_to include(cvl_kra.inquiry_name)
  end
end
World(KraDirectLookupHelpers)

Given('the fund has a tested KRA connection') do
  ENV["AWS_REGION"] = "ap-south-1"
  cvl_kra
  FactoryBot.create(:kra_connection, entity: @entity)
end

Given("Digio's KRA fetch is being counted") do
  fake_kra(json_answer(kra_spec_sample_answer(pan: @ckyc_kra_kyc.PAN)))
end

Given('CVL holds the record with status {string}') do |status|
  cvl_kra.holds(status)
end

Given('CVL holds the record with status {string} and permanent state code {string}') do |status, code|
  cvl_kra.holds(status, APP_PER_STATE: code)
end

Given("CVL's inquiry names the PAN holder {string}") do |name|
  cvl_kra.inquiry_name = name
end

Given('another fund has a tested KRA connection') do
  FactoryBot.create(:kra_connection, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
end

Given("the fund's KRA connection is for UAT and UAT is allowed") do
  allow(ENV).to receive(:[]).and_call_original
  allow(ENV).to receive(:[]).with("KRA_ALLOW_UAT").and_return("1")
  fund_kra_connection.update_columns(environment: "uat")
  expect(fund_kra_connection).to be_usable
end

Given('the fund has no KRA service provider') do
  @entity.entity_setting.update!(kra_service_provider: nil)
end

Given("the fund's KRA connection holds the token {string}") do |token|
  fund_kra_connection.update!(token:, token_expires_at: 1.day.from_now)
end

Given("CVL rejects the next inquiry's token") do
  cvl_kra.answer_once("GetPanStatus", refuse: ["WEBERR-020", "Invalid token"])
end

When('I look up KRA for another KYC with PAN {string}') do |pan|
  other = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                           PAN: pan, birth_date: Date.new(1985, 8, 16), verified: false)
  visit(download_kra_data_investor_kyc_path(other))
end

Then('CVL was asked who holds PAN {string}') do |pan|
  expect(cvl_kra.calls_to("GetPanStatus").map(&:payload)).to eq([{ "pan" => pan, "poscode" => "POS0001" }])
end

Then('CVL was asked for the record at {string} with date {string}') do |holder, date|
  expect(cvl_fetches).to eq([{ "APP_PAN_NO" => @ckyc_kra_kyc.PAN, "APP_DOB_INCORP" => date, "APP_POS_CODE" => "POS0001",
                               "APP_RTA_CODE" => "POS0001", "APP_KRA_CODE" => holder, "FETCH_TYPE" => "E" }])
end

Then('CVL was asked for {int} record(s)') do |count|
  expect(cvl_fetches.size).to eq(count)
end

Then('CVL was asked for a token {int} time(s)') do |count|
  expect(cvl_kra.calls_to("GetToken").size).to eq(count)
end

Then('the inquiries carried the tokens {string} and then the new one') do |token|
  expect(cvl_kra.calls_to("GetPanStatus").map { |call| call.headers["token"] }).to eq([token, CvlKraFake::TOKEN])
end

Then("Digio's KRA fetch was not called") do
  expect(digio_kra_calls).to eq(0)
end

Then('the KRA answer is validated as {string} for {string}') do |status, name|
  row = kra_row.reload
  expect([row.status, row.kra_status, row.kra_status_code, row.full_name]).to eq(["Success", status, "007", name])
end

Then("the KYC's addresses are CVL's {string}") do |address|
  kyc = @ckyc_kra_kyc.reload
  expect([kyc.address, kyc.corr_address]).to eq([address, address])
end

Then('the KRA call log holds the inquiry naming {string} and the fetch, and no login or secret') do |name|
  row = kra_row.reload
  expect(row.request_data.values.pluck("call")).to eq(%w[GetPanStatus SolicitPANDetailsFetchALLKRA])
  expect(row.response_data.values.first.dig("resdtls", "APP_PAN_INQ", "APP_NAME")).to eq(name)
  expect(row.response_data.values.last.dig("resdtls", "KYC_DATA", "APP_PAN_NO")).to eq(row.PAN)
  expect(row.response.to_json).not_to include(name)
  log = [row.request_data, row.response_data].to_json
  ["GetToken", CvlKraFake::TOKEN, *KraDirectConnectionSteps::KRA_SECRETS.values].each { |text| expect(log).not_to include(text) }
end

Then('the KRA data page in debug mode shows none of the call log') do
  expect_no_call_log_in_debug_page_or_json
end

Then('the KRA data as JSON has none of the call log') do
  visit kyc_data_path(kra_row, format: :json)
  expect(JSON.parse(page.source).keys).not_to include("request_data", "response_data")
end

Then('the investor sees none of the call log in debug mode or as JSON') do
  Capybara.reset_sessions!
  log_in(@investor_user)
  expect_no_call_log_in_debug_page_or_json
end

Then('support sees both CVL calls in debug mode and as JSON') do
  Capybara.reset_sessions!
  @user.add_role(:support)
  log_in(@user)
  visit kyc_data_path(kra_row, debug: true)
  ["GetPanStatus", "SolicitPANDetailsFetchALLKRA", cvl_kra.inquiry_name].each { |text| expect(page).to have_content(text) }
  visit kyc_data_path(kra_row, format: :json)
  expect(JSON.parse(page.source).keys).to include("request_data", "response_data")
end

Then('a KRA lookup goes to Digio while the fund\'s connection is {string}') do |label|
  fund_kra_connection.update_columns(status: KraConnection::STATUS_LABELS.invert.fetch(label))
  before = digio_kra_calls
  run_kra_lookup
  expect(digio_kra_calls).to eq(before + 1)
  expect(kra_request_bodies.last).to include(pan_no: "ABCDE1234F", dob: "16/08/1985", fetch_type: "E", service_provider: "CDSL")
end

Then('a KRA lookup in production goes to Digio') do
  kra_data = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true).reload
  allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
  usable = kra_data.entity.kra_connection.usable?
  RSpec::Mocks.space.proxy_for(Rails).reset
  expect(usable).to be(false)

  allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
  KycVerify.new.get_kra_pan_response(kra_data)
  RSpec::Mocks.space.proxy_for(Rails).reset
  expect(digio_kra_calls).to eq(1)
end

Then('KRA can be switched on for the fund without a service provider') do
  @entity.reload.permissions.unset(:enable_kra)
  @entity.save!
  @entity.permissions.set(:enable_kra)
  expect(@entity).to be_valid, @entity.errors.full_messages.to_sentence
  fund_kra_connection.destroy!
  @entity.reload.permissions.set(:enable_kra)
  expect(@entity).not_to be_valid
end

module KraDirectLookupHelpers
  def fresh_kra_lookup
    KycData.kra.where(investor_kyc_id: @ckyc_kra_kyc.id).delete_all
    visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc))
  end
end

Then('a KRA lookup where CVL reports status {string} shows {string}') do |status, message|
  cvl_kra.holds(status)
  fresh_kra_lookup
  expect(page).to have_content(message)
end

Then('a KRA lookup where CVL holds status {string} shows {string}') do |status, message|
  cvl_kra.holds(status, APP_STATUS: status[1, 2])
  fresh_kra_lookup
  expect(page).to have_content(message)
end

Then('a KRA lookup where CVL refuses the fetch with {string} shows {string}') do |code, message|
  cvl_kra.holds("007")
  cvl_kra.refuse("SolicitPANDetailsFetchALLKRA", code)
  fresh_kra_lookup
  expect(page).to have_content(message)
end

Then('a KRA lookup where CVL answers junk shows {string}') do |message|
  cvl_kra.answer("GetPanStatus", raw: "<html>junk</html>")
  fresh_kra_lookup
  expect(page).to have_content(message)
  expect(kra_row.reload.status).to eq("Unavailable")
end

Then('a KRA lookup where CVL times out shows {string}') do |message|
  cvl_kra.answer("GetPanStatus", timeout: true)
  fresh_kra_lookup
  expect(page).to have_content(message)
  expect(kra_row.reload.status).to eq("Unavailable")
end

Then('nothing from the KRA answer can be copied to the KYC') do
  row = kra_row.reload
  expect([row.status, row.full_name, row.perm_address, row.corr_address, row.email, row.phone_from_response]).to eq(["Failed", nil, nil, nil, nil, nil])
  expect(page).to have_no_button("Use selected")
end

Then("support sees the request, the inquiry answer and CVL's {string} in debug mode") do |code|
  @user.add_role(:support)
  visit kyc_data_path(kra_row, debug: true)
  ["GetPanStatus", "SolicitPANDetailsFetchALLKRA", "16/08/1985", cvl_kra.inquiry_name, code].each { |text| expect(page).to have_content(text) }
end

Then('re-opening the KRA step shows {string} without calling CVL') do |message|
  before = cvl_kra.calls.size
  visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc))
  expect(page).to have_content(message)
  expect(cvl_kra.calls.size).to eq(before)
end

Given('CVL answers the fetch with the record of PAN {string}') do |pan|
  cvl_kra.holds("007", APP_PAN_NO: pan, APP_NAME: "SOMEBODY ELSE")
end

Then('nothing of the record for PAN {string} is stored') do |pan|
  row = kra_row.reload
  expect([row.status, row.response]).to eq(["Unavailable", nil])
  stored = [row.request_data, row.response_data].to_json
  [pan, "SOMEBODY ELSE", "12 Lake View"].each { |text| expect(stored).not_to include(text) }
  expect(page).to have_no_content("SOMEBODY ELSE")
end

Given('CVL refuses the fetch with {string}') do |code|
  cvl_kra.holds("007")
  cvl_kra.refuse("SolicitPANDetailsFetchALLKRA", code, "made-up refusal naming ABCDE1234F")
  ActionMailer::Base.deliveries.clear
end

Then('the KRA answer is recorded as {string}') do |status|
  row = kra_row.reload
  expect(row.status).to eq(status)
  expect(row.response_data.values.last["error_code"]).to eq("WEBERR-013")
end

Then('support was emailed once about {string}, with nothing about the investor') do |code|
  connection = fund_kra_connection
  sent = ActionMailer::Base.deliveries.select { |email| email.subject == "KRA account refused for #{@entity.name}" }
  expect(sent.size).to eq(1)
  expect(connection.setup_alerted_on).to eq(Time.current.in_time_zone("Asia/Kolkata").to_date)
  expect(connection.claim_setup_alert!).to be(false)

  mail = KraOpsMailer.with(kra_connection_id: connection.id, code:).setup_refused
  body = mail.body.decoded
  expect(mail.subject).to eq("KRA account refused for #{@entity.name}")
  expect(body).to include(@entity.name, code, "allowed to fetch KYC records")
  ["ABCDE1234F", "Rahul", "16/08/1985", "made-up refusal"].each { |text| expect(body).not_to include(text) }
end

Then('the KRA data page explains {string} as a problem with the fund\'s KRA account') do |status|
  visit kyc_data_path(kra_row)
  badge = find("span.badge", text: status)
  expect(badge[:title]).to eq(CkycKraService::KRA_SETUP_REFUSED)
end

Then('the KRA call log ends with a time-out at {string}') do |path|
  row = kra_row.reload
  expect(row.request_data.values.last["call"]).to eq(path)
  expect(row.response_data.values.map(&:to_s).grep(/CVL not reached: timeout/)).not_to be_empty
end
