module CkycDirectLookupSteps
  def direct_ckyc_row
    CkycKraService.new.fetch_ckyc_data(@ckyc_kra_kyc, phone: "9820012345", create: true)
  end

  def ops_emails(subject)
    ActionMailer::Base.deliveries.select { |mail| mail.subject.to_s.start_with?(subject) }
  end

  def downloaded_ckyc_row
    ckyc_row.reload.tap { |row| expect(row.status).to eq("Success") }
  end

  def fund_gateway
    Ckyc::Cersai::Gateway.new(@entity.reload.ckyc_connection)
  end
end
World(CkycDirectLookupSteps)

Given('the entity is named {string}') do |name|
  @entity.update!(name:)
end

Given('the date is {string}') do |time|
  travel_to Time.find_zone!("Asia/Kolkata").parse(time)
end

When('the date becomes {string}') do |time|
  travel_to Time.find_zone!("Asia/Kolkata").parse(time)
end

Given("CERSAI's record for the OTP has:") do |table|
  details = CersaiCkycFake.personal_details(**table.rows_hash.symbolize_keys)
  cersai_ckyc.answer(:validate_otp, pid: CersaiCkycFake.record_pid(details))
end

Given("CERSAI's record for the OTP has a PAN card image") do
  pan_card = { "SEQUENCE_NO" => "2", "IMAGE_TYPE" => "pdf", "IMAGE_CODE" => "03", "IMAGE_DATA" => Base64.strict_encode64("%PDF-1.4 pan card") }
  cersai_ckyc.answer(:validate_otp, pid: CersaiCkycFake.record_pid(images: [CersaiCkycFake.default_image, pan_card]))
end

Then('selecting the downloaded CKYC data attaches the PAN card to the KYC') do
  row = downloaded_ckyc_row
  expect(row.get_image_data.pluck("image_type")).to eq(%w[PHOTO PAN])

  kyc = @ckyc_kra_kyc.reload
  kyc.attach_registry_pan_image(row, User.where(entity_id: @entity.id).first || FactoryBot.create(:user, entity: @entity))
  document = kyc.documents.where(name: "Upload Pan Card").sole
  expect(document.file.original_filename).to end_with(".pdf")
end

CKYC_COMPANY_DOCUMENT = Base64.strict_encode64("%PDF-1.4 certificate of incorporation").freeze
CKYC_PARTNER_PHOTO = Base64.strict_encode64("partner photograph").freeze

Given('CERSAI answers the company download with a partner and tax details') do
  details = CersaiCkycFake.personal_details(
    CONSTI_TYPE: "J", FULLNAME: "Lakeview Traders", FNAME: "", LNAME: "", PAN: "AAACL1234K", DOB: "14-06-2011",
    PLACE_INC: "Mumbai", DATE_COMM_BUS: "01-07-2011", COUN_INC: "IN", TIN_GST: "27AAACL1234K1Z5", TIN_COUN: "IN"
  )
  partner = { "SEQUENCE_NO" => "1", "REL_TYPE" => "08", "FNAME" => "Meera", "MNAME" => "", "LNAME" => "Shah", "DOB" => "03-04-1980",
              "PAN" => "AAAPS1234C", "ADD_LINE1" => "7 Hill Road", "ADD_CITY" => "Mumbai", "PHOTO_DATA" => CKYC_PARTNER_PHOTO, "PERM_POI_DATA" => "" }
  document = { "SEQUENCE_NO" => "1", "IMAGE_TYPE" => "pdf", "IMAGE_CODE" => "19", "IMAGE_DATA" => CKYC_COMPANY_DOCUMENT }
  cersai_ckyc.answer(:download_business, pid: CersaiCkycFake.record_pid(details, images: [document], related_persons: [partner]))
end

Then("the saved CKYC record has the company's GST number, country of incorporation and business start date") do
  details = KycData.ckyc.find_by!(PAN: "AAACL1234K").response["personal_details"]
  expect(details).to include("tin_gst_reg_no" => "27AAACL1234K1Z5", "tin_issuing_country" => "IN",
                             "country_incorp" => "IN", "commence_date" => "01-07-2011", "place_of_incorporation" => "Mumbai")
end

Then('the saved CKYC record has the partner with their PAN, date of birth and address') do
  partners = KycData.ckyc.find_by!(PAN: "AAACL1234K").response["related_person_details"]
  expect(partners.sole).to include("rel_type" => "08", "fname" => "Meera", "lname" => "Shah", "dob" => "03-04-1980",
                                   "pan" => "AAAPS1234C", "add_line1" => "7 Hill Road", "add_city" => "Mumbai")
  expect(partners.sole.keys).not_to include("mname", "perm_poi_data")
end

Then("the KYC data page's record table shows the partner without their photo") do
  table = KycData.ckyc.find_by!(PAN: "AAACL1234K").get_json_table
  expect(table).to include("Meera", "7 Hill Road")
  expect(table).not_to include(CKYC_PARTNER_PHOTO)
end

Then("the saved CKYC record has its document and the partner's photo") do
  record = KycData.ckyc.find_by!(PAN: "AAACL1234K").response
  expect(record["image_details"].sole["data"]).to eq(CKYC_COMPANY_DOCUMENT)
  expect(record["related_person_details"].sole["photo_data"]).to eq(CKYC_PARTNER_PHOTO)
end

Then("the call log has the download's answer without the document or the partner's photo") do
  logged = KycData.ckyc.find_by!(PAN: "AAACL1234K").response_data
  answer = logged.values.filter_map { |entry| entry["download_response"] }.sole
  expect(answer["image_details"]).to eq([{ "type" => "19", "extension" => "pdf" }])
  expect(answer["related_person_details"].sole).to include("fname" => "Meera")
  expect(logged.to_json).not_to include(CKYC_COMPANY_DOCUMENT, CKYC_PARTNER_PHOTO)
end

Given("CERSAI's search finds two records with photos") do
  photo = Base64.strict_encode64(File.binread("public/img/logo_big.png"))
  records = %w[INHELN17011111 INHELN22222222].map do |reference_id|
    CersaiCkycFake.search_record(reference_id:, photo:, number: "XXXXXXXXXX#{reference_id.last(4)}")
  end
  cersai_ckyc.finds(*records)
end

Given('CERSAI answers a resend with {int} attempt left') do |left|
  cersai_ckyc.refuse(:resend_otp, CersaiCkycFake.resent_text(left:))
end

Given('CERSAI answers the search unsigned with {string}') do |text|
  cersai_ckyc.refuse(:search, text, unsigned: true)
end

Given('CERSAI answers the search with a record {}') do |how|
  spec = { "signed by someone else" => { wrong_signer: true },
           "without a signature" => { unsigned: true },
           "encrypted to another key" => { wrong_recipient: true } }.fetch(how)
  cersai_ckyc.answer(:search, pid: CersaiCkycFake.search_pid([CersaiCkycFake.search_record]), **spec)
end

Given("the fund's last CERSAI request number is {int}") do |number|
  @entity.reload.ckyc_connection.update_columns(request_number: number)
end

Then("the fund's last CERSAI request number is still {int}") do |number|
  expect(@entity.reload.ckyc_connection.request_number).to eq(number)
end

Given('the fund has {int} other KYCs') do |count|
  count.times { FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual", verified: false) }
end

Given("the KYC's form already has the CKYC and KRA status fields") do
  @ckyc_kra_kyc.reload.send(:ensure_registry_status_fields)
end

When('{int} searches and {int} OTP requests are sent for the fund') do |searches, otps|
  searches.times { fund_gateway.search(pan: "ABCDE1234F") }
  otps.times { fund_gateway.request_otp(reference_id: "INHELN17011111", mobile: "9820012345") }
end

When('{string} sends a search') do |name|
  Ckyc::Cersai::Gateway.new(ckyc_connection_for(name)).search(pan: "ABCDE1234F")
end

When('{int} OTPs have been sent in the last 30 minutes') do |count|
  ckyc_row.update_columns(otp_resend_count: count, otp_sent_at: 2.minutes.ago)
end

When('I open the CKYC step of the KYC again') do
  visit fetch_ckyc_data_investor_kyc_path(@ckyc_kra_kyc)
end

When('the CKYC search of the KYC runs') do
  CkycKraService.new.search_ckyc_data_and_send_otp(direct_ckyc_row)
end

When('the CKYC search of the KYC runs, counting queries') do
  row = KycData.find(direct_ckyc_row.id)
  @query_count = 0
  counter = lambda do |*, payload|
    @query_count += 1 unless payload[:cached] || %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE|ROLLBACK)/i)
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { CkycKraService.new.search_ckyc_data_and_send_otp(row) }
end

Then('the search step ran at most {int} database queries') do |limit|
  expect(@query_count).to be <= limit
end

Then('CERSAI was called at exactly:') do |table|
  expect(cersai_ckyc.calls.map(&:url)).to eq(table.raw.flatten)
end

Then("the OTP request's auth factor was {string} {string}") do |type, value|
  expect(cersai_ckyc.calls_to(:request_otp).sole.pid.values_at("AUTH_FACTOR_TYPE", "AUTH_FACTOR")).to eq([type, value])
end

Then('each offered CKYC record shows its photo') do
  expect(page).to have_css("[data-testid='ckyc-candidates'] img[src^='data:image/jpg;base64,iVBOR']", count: 2, visible: :all)
end

Then('ops got {int} {string} email(s)') do |count, subject|
  expect(ops_emails(subject).size).to eq(count)
end

Then('the setup refused email does not mention {string}') do |text|
  mail = ops_emails("CKYC setup refused").sole
  body = mail.html_part ? mail.html_part.body.decoded : mail.body.decoded
  expect(body).to include("CERSAI said")
  expect(body).not_to include(text)
end

Then('the downloaded CKYC record has name {string} and date of birth {string}') do |name, date|
  row = downloaded_ckyc_row
  expect(row.full_name).to eq(name)
  expect(row.response_birth_date).to eq(Date.parse(date))
end

Then("the downloaded CKYC record's permanent address includes {string}") do |text|
  expect(downloaded_ckyc_row.perm_address).to include(text)
end

Then("the downloaded CKYC record's {string} is {string}") do |field, value|
  expect(downloaded_ckyc_row.response.dig("personal_details", field)).to eq(value)
end

Then('the CKYC data has no record and no reference id') do
  row = ckyc_row.reload
  expect(row.response).to be_blank
  expect(row.external_identifier).to be_nil
  expect(row.ckyc_search_candidates).to be_empty
end

Then("the fund's CKYC connection still has status {string}") do |status|
  expect(@entity.reload.ckyc_connection.status).to eq(status)
end

Then('the CKYC call log names the steps {string}') do |steps|
  requests = ckyc_row.reload.request_data.sort_by { |at, _| at.to_s }.map(&:last)
  expect(requests.pluck("step")).to eq(steps.split(", "))
  expect(requests.pluck("request_number")).to eq(%w[00000001 00000002 00000002])
end

Then('the CKYC call log holds no key, signature, encrypted payload or OTP {string}') do |otp|
  row = ckyc_row.reload
  logged = [row.request_data, row.response_data].to_json
  ["PRIVATE KEY", "Signature", "SignatureValue", "DigestValue", "SESSION_KEY", "session_key", otp].each do |secret|
    expect(logged).not_to include(secret)
  end
  sealed = cersai_ckyc.calls.flat_map { |call| Nokogiri::XML(call.body).xpath("//CKYC_INQ/SESSION_KEY | //CKYC_INQ/PID").map(&:text) }
  sealed.each { |value| expect(logged).not_to include(value.first(40)) }
end

Given("the fund's CKYC server is {string}") do |ip|
  @entity.reload.ckyc_connection.update_columns(server_ip: ip)
  allow(Net::HTTP).to receive(:new).and_call_original
end

Then('the CERSAI connection to {string} was opened through {string} port {int}') do |host, proxy, port|
  expect(Net::HTTP).to have_received(:new).with(host, 443, proxy, port).at_least(:once)
end

When('the CERSAI connection for a live search is prepared') do
  @cersai_http = Ckyc::Cersai::Transport.http_for(Ckyc::Cersai::Registry.for("live").url(:search), "10.0.1.111")
end

Then("it accepts nothing older than TLS 1.3 and verifies the server's certificate") do
  expect(@cersai_http.use_ssl?).to be(true)
  expect(@cersai_http.min_version).to eq(OpenSSL::SSL::TLS1_3_VERSION)
  expect(@cersai_http.verify_mode).to eq(OpenSSL::SSL::VERIFY_PEER)
end

Given("CERSAI's search is answered with HTTP {int} and the body {string}") do |status, body|
  cersai_ckyc.answer(:search, status:, raw: body)
end

When('the connection test of the fund runs') do
  Ckyc::ConnectionTest.call(@entity.reload.ckyc_connection)
end

Then("the fund's connection test failed with {string}") do |message|
  connection = @entity.reload.ckyc_connection
  expect([connection.status, connection.last_test_message]).to eq(["failed", message])
end

Given('the server log is captured') do
  @server_log = []
  allow(Rails.logger).to receive(:info).and_wrap_original do |original, *args, &block|
    @server_log << args.first.to_s
    original.call(*args, &block)
  end
end

Then('the server log has the CERSAI exchange for the steps {string}') do |steps|
  parts = %w[request request_xml response_xml response]
  steps.split(", ").each do |step|
    parts.each do |part|
      expect(@server_log).to include(a_string_matching(/\Ackyc_direct\.#{part} connection_id=\d+ step=#{step} request_number=\d{8} /))
    end
  end
end

Then("the server log's CERSAI lines include {string}") do |text|
  expect(@server_log.grep(/\Ackyc_direct\./).join("\n")).to include(text)
end

Then("the server log's CERSAI lines do not include {string}") do |text|
  expect(@server_log.grep(/\Ackyc_direct\./).join("\n")).not_to include(text)
end

Then('a CERSAI answer with a photo is logged without the photo, whichever way the photo is wrapped') do
  photo = [Random.bytes(60_000)].pack("m")
  log = Ckyc::Cersai::ExchangeLog.new(connection_id: 1, step: "download", number: "00000042")
  wrappings = ["", "\n", "\r\n", "&#13;\n", "\n      "]
  wrappings.each do |wrap|
    @server_log.clear
    log.write("response", "<NAME>Ravi Kumar</NAME><IMAGE_DATA>#{photo.gsub("\n", wrap)}</IMAGE_DATA>")
    expect(@server_log.sole).to include("<NAME>Ravi Kumar</NAME>", "80000 chars]")
    expect(@server_log.sole.length).to be < 300
  end
end

When("the OTP is posted for another KYC of the fund with the first KYC's request number") do
  number = ckyc_row.reload.pending_otp_request_id
  expect(number).to be_present
  kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual", verified: false, PAN: "ZZZZZ9999Z")
  @other_ckyc_row = KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: "ZZZZZ9999Z", phone: "9999999999")
  path = Rails.application.routes.url_helpers.download_ckyc_with_otp_kyc_data_path(@other_ckyc_row)
  page.execute_script(<<~JS, path, number)
    const form = document.createElement("form")
    form.method = "post"; form.action = arguments[0]; form.dataset.turbo = "false"
    const token = document.querySelector("meta[name=csrf-token]")?.content || ""
    const fields = { _method: "put", otp: "482913", request_id: arguments[1], authenticity_token: token }
    for (const [name, value] of Object.entries(fields)) {
      const input = document.createElement("input"); input.name = name; input.value = value; form.appendChild(input)
    }
    document.body.appendChild(form); form.submit()
  JS
end

Then('CERSAI was not asked to validate any OTP') do
  expect(cersai_ckyc.calls_to(:validate_otp)).to be_empty
end

Then('the other KYC has no CKYC record') do
  row = @other_ckyc_row.reload
  expect(row.status).not_to eq("Success")
  expect(row.response).to be_blank
end
