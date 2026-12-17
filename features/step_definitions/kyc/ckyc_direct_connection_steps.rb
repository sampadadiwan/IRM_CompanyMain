module CkycDirectConnectionSteps
  def direct_key_pem(description)
    case description
    when "none" then ""
    when "acme-test with Windows line endings" then CersaiCkycFixtures.key_pem("acme-test").gsub("\n", "\r\n")
    when "acme-test behind a passphrase"
      CersaiCkycFixtures.key("acme-test").private_to_pem(OpenSSL::Cipher.new("aes-256-cbc"), "a passphrase")
    else CersaiCkycFixtures.key_pem(description)
    end
  end

  def direct_cert_pem(description)
    case description
    when "none" then ""
    when "acme-test, expired"
      key = CersaiCkycFixtures.key("acme-test")
      cert = OpenSSL::X509::Certificate.new(CersaiCkycFixtures.cert_pem("acme-test"))
      cert.not_before = 2.years.ago
      cert.not_after = 2.weeks.ago
      cert.sign(key, OpenSSL::Digest.new("SHA256")).to_pem
    else CersaiCkycFixtures.cert_pem(description)
    end
  end

  def direct_connection(name, environment, pair, status)
    entity = ckyc_fund(name)
    entity.entity_setting.update!(fi_code: "IN13819") if entity.entity_setting.fi_code.blank?
    CkycConnection.create!(entity:, environment:, server_ip: test_server_ip(entity), **ckyc_test_signing_pair(pair))
                  .tap { |c| c.update_columns(status: status.parameterize(separator: "_")) }
  end
end
World(CkycDirectConnectionSteps)

Given('the CKYC app runs in the India region') do
  ENV["AWS_REGION"] = "ap-south-1"
end

Given('{string} has a direct {string} CKYC connection with key {string} that is {string}') do |name, environment, pair, status|
  direct_connection(name, environment, pair, status)
end

Given("{string}'s CKYC connection still holds a Digio service address and login") do |name|
  ckyc_connection_for(name).update_columns(service_url: "http://ckyc-acme.test:1431", api_client_id: "acme-app")
end

Given('CKYC is off for {string}') do |name|
  expect(ckyc_fund(name).permissions.enable_ckyc?).to be(false)
end

Given('{int} other funds have CKYC connections') do |count|
  count.times { |i| direct_connection("Other fund #{i + 1}", "uat", "fund-test", "Connected") }
end

Given('CERSAI answers searches with {string}') do |text|
  cersai_ckyc.refuse(:search, text)
end

Given('CERSAI answers searches with one record') do
  cersai_ckyc.finds(CersaiCkycFake.search_record)
end

Given('CERSAI answers searches with a record signed by someone else') do
  cersai_ckyc.answer(:search, pid: CersaiCkycFake.search_pid([CersaiCkycFake.search_record]), wrong_signer: true)
end

Given("the entity's CKYC connection has no signing key") do
  %i[search_ckyc send_otp download_ckyc_response resend_ckyc_otp].each { |call| allow_any_instance_of(KycVerify).to receive(call).and_call_original }
  @entity.reload.ckyc_connection.update_columns(signing_private_key: nil, status: "connected")
end

When('I add a direct CKYC connection for {string} with key {string} and certificate {string}') do |name, key, cert|
  fund = ckyc_fund(name)
  visit new_admin_ckyc_connection_path
  select fund.name, from: "ckyc_connection[entity_id]"
  select CkycConnection::ENVIRONMENT_LABELS.fetch("uat"), from: "ckyc_connection[environment]"
  fill_in "ckyc_connection[signing_private_key]", with: direct_key_pem(key)
  fill_in "ckyc_connection[signing_cert_pem]", with: direct_cert_pem(cert)
  fill_in "ckyc_connection[server_ip]", with: test_server_ip(fund)
  click_on "Create CKYC connection"
end

When('I replace the signing key and certificate of {string} with {string}') do |name, pair|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  fill_in "ckyc_connection[signing_private_key]", with: direct_key_pem(pair)
  fill_in "ckyc_connection[signing_cert_pem]", with: direct_cert_pem(pair)
  click_on "Update CKYC connection"
end

When('I save the CKYC connection for {string} with the signing key left blank') do |name|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  fill_in "ckyc_connection[signing_private_key]", with: ""
  click_on "Update CKYC connection"
end

When('I test the CKYC connection for {string}') do |name|
  visit admin_ckyc_connection_path(ckyc_connection_for(name))
  click_on "Test connection"
end

When('the connection test of {string} runs') do |name|
  connection = ckyc_connection_for(name)
  @query_count = 0
  counter = lambda do |*, payload|
    @query_count += 1 unless payload[:cached] || %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE|ROLLBACK)/i)
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { Ckyc::ConnectionTest.call(connection) }
end

Then('it ran at most {int} database queries') do |limit|
  expect(@query_count).to be <= limit
end

Then('the CKYC connection pages for {string} show none of the Digio or unused fields') do |name|
  connection = ckyc_connection_for(name)
  labels = ["RE ID (CERSAI)", "Branch code", "Region code", "Service URL", "API client ID", "API client secret"]
  fields = %w[re_id branch_code region_code service_url api_client_id api_client_secret]

  [new_admin_ckyc_connection_path, edit_admin_ckyc_connection_path(connection)].each do |path|
    visit path
    expect(page).to have_field("ckyc_connection[signing_private_key]")
    fields.each do |field|
      expect(page).to have_no_field("ckyc_connection[#{field}]")
    end
  end

  [admin_ckyc_connection_path(connection), admin_ckyc_connections_path].each do |path|
    visit path
    expect(page).to have_text("Acme Capital")
    labels.each { |label| expect(page).to have_no_text(label, exact: false) }
  end
end

Then('the CKYC connection for {string} is signed with {string}') do |name, pair|
  connection = ckyc_connection_for(name)
  expect(connection.signing_private_key).to eq(CersaiCkycFixtures.key_pem(pair))
  expect(OpenSSL::X509::Certificate.new(connection.signing_cert_pem).check_private_key(connection.signing_key)).to be(true)
end

Then('{string} has no CKYC connection') do |name|
  expect(ckyc_connection_for(name)).to be_nil
end

Then('the connection test message is {string}') do |message|
  expect(ckyc_connection_for("Acme Capital").last_test_message).to eq(message)
end

Then('CERSAI was called only at {string}') do |url|
  expect(cersai_ckyc.calls.map(&:url)).to eq([url])
end

Then('CERSAI was not called') do
  expect(cersai_ckyc.calls).to be_empty
end

Then('the requests to CERSAI carried the numbers {string}') do |numbers|
  expect(cersai_ckyc.calls.map(&:number)).to eq(numbers.split(", "))
end

Then('the key {string} is on none of the admin pages, JSON or audits of {string}\'s connection') do |pair, name|
  connection = ckyc_connection_for(name)
  secret = CersaiCkycFixtures.key_pem(pair).lines[5].strip
  [admin_ckyc_connection_path(connection), edit_admin_ckyc_connection_path(connection), admin_ckyc_connections_path].each do |path|
    visit path
    expect(page.html).not_to include(secret), "#{path} shows the key"
  end
  expect(connection.to_json).not_to include(secret)
  expect(connection.to_json).not_to include("signing_private_key")
  expect(connection.audits.to_json).not_to include(secret)
  expect(connection.audits.to_json).not_to include("signing_private_key")
end

Then('the CKYC connection form for {string} asks for a replacement key and has no consumer secret field') do |name|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  field = find_field("ckyc_connection[signing_private_key]")
  expect(field.value.to_s.strip).to eq("")
  expect(field["placeholder"]).to include("replace")
  expect(page).to have_no_field(/consumer/i)
  expect(page.html).not_to match(/consumer_secret/i)
end

Then("{string}'s CKYC connection has no signing key and keeps its certificate") do |name|
  connection = ckyc_connection_for(name)
  expect(connection.signing_private_key).to be_blank
  expect(connection.signing_cert_pem).to eq(CersaiCkycFixtures.cert_pem("acme-test"))
end

Then('the page shows the text {string} and not its markup') do |text|
  expect(page).to have_content(text)
  expect(page).to have_no_css("b", text: "Acme", exact_text: true)
end

Then('the CKYC connection page of the entity says the signing key is not added') do
  connection = @entity.reload.ckyc_connection
  step 'I am signed in as a CapHive super user'
  visit admin_ckyc_connection_path(connection)
  expect(page).to have_content("Not added. CKYC lookups don't run for this fund until it is.")
end

Given('no fund has a CKYC connection') do
  CkycConnection.destroy_all
end

Given("CERSAI's certificate file cannot be read") do
  allow(Ckyc::Cersai::Registry).to receive(:load_certificate).and_raise(OpenSSL::X509::CertificateError, "not enough data")
end

Then('the CERSAI certificate email says {string}') do |text|
  mail = ops_emails("CERSAI certificate for CKYC lookups expires").sole
  body = mail.html_part ? mail.html_part.body.decoded : mail.body.decoded
  expect([mail.subject, body].join(" ")).to include(text)
end

Then('the signing certificate\'s row shows its valid-until date') do
  expires = ckyc_connection_for("Acme Capital").certificate_expires_on("signing")
  within("#cert_signing") { expect(page).to have_content(I18n.l(expires)) }
end

When('I click {string} next to the signing certificate') do |label|
  within("#cert_signing") { click_on label }
end

Then("the download is {string}'s signing certificate") do |name|
  expect(page.response_headers["Content-Disposition"]).to include("attachment")
  expect(page.body).to eq(ckyc_connection_for(name).signing_cert_pem)
end

Then('the only certificate download offered is the signing certificate') do
  within("#ckyc_certificates") do
    expect(page).to have_link("Download", count: 1)
    within("#cert_signing") { expect(page).to have_link("Download") }
  end
end

When('I request the certificate download {string} of {string}') do |certificate, name|
  visit certificate_admin_ckyc_connection_path(ckyc_connection_for(name), name: certificate)
end

Then('the certificate download is not found and carries no key') do
  expect(page.status_code).to eq(404)
  expect(page.body).not_to include("PRIVATE KEY")
end

Then("{string}'s CKYC connection remembers the CERSAI alert for {string}") do |name, date|
  expect(ckyc_connection_for(name).expiry_alerts["cersai"]).to eq(date)
end
