module KraDirectConnectionSteps
  KRA_SECRETS = {
    "password" => "made-up-password",
    "api_key" => "made-up-api-key",
    "aes_key" => Base64.strict_encode64(CvlKraFake::KEY)
  }.freeze

  def kra_connection_for(name)
    ckyc_fund(name).reload.kra_connection
  end

  def kra_create_connection(name, status: "Connected", environment: "live")
    FactoryBot.create(:kra_connection, entity: ckyc_fund(name), environment:, status: KraConnection::STATUS_LABELS.invert.fetch(status))
  end

  def kra_add_through_admin(name, aes_key: KRA_SECRETS["aes_key"])
    fund = ckyc_fund(name)
    visit new_admin_kra_connection_path
    select fund.name, from: "kra_connection[entity_id]"
    select "Live", from: "kra_connection[environment]"
    fill_in "kra_connection[username]", with: "webuser"
    fill_in "kra_connection[pos_code]", with: "POS0001"
    fill_in "kra_connection[password]", with: KRA_SECRETS["password"]
    fill_in "kra_connection[api_key]", with: KRA_SECRETS["api_key"]
    fill_in "kra_connection[aes_key]", with: aes_key
    fill_in "kra_connection[server_ip]", with: test_server_ip(fund)
    click_on "Create KRA connection"
  end
end
World(KraDirectConnectionSteps)

After('@kra-http') do
  ENV.delete("AWS_REGION")
end

Given('CVL is faked') do
  cvl_kra
end

Given('{string} has a KRA connection that is {string}') do |name, status|
  kra_create_connection(name, status:)
end

Given("{string}'s KRA connection holds a token") do |name|
  kra_connection_for(name).update!(token: CvlKraFake::TOKEN, token_expires_at: 1.day.from_now)
end

Given('CVL refuses the login with {string}') do |code|
  cvl_kra.refuse("GetToken", code)
end

Given('CVL does not answer the login') do
  cvl_kra.answer("GetToken", timeout: true)
end

Given('a company admin of {string} is signed in') do |name|
  @user = FactoryBot.create(:user, entity: ckyc_fund(name))
  @user.add_role(:company_admin)
  log_in(@user)
end

When('I add a KRA connection for {string}') do |name|
  kra_add_through_admin(name)
end

When('I add a KRA connection for {string} with a 10-byte encryption key') do |name|
  kra_add_through_admin(name, aes_key: Base64.strict_encode64("ten-bytes!"))
end

When('I test the KRA connection for {string}') do |name|
  @kra_log_lines = []
  lines = @kra_log_lines
  allow(Rails.logger).to receive(:info).and_wrap_original do |original, *args, &block|
    lines << args.first.to_s if args.first.to_s.start_with?("kra_direct.")
    original.call(*args, &block)
  end
  visit admin_kra_connection_path(kra_connection_for(name))
  click_on "Test connection"
end

When("I change only the POS code of {string}'s KRA connection to {string}") do |name, pos_code|
  visit edit_admin_kra_connection_path(kra_connection_for(name))
  fill_in "kra_connection[pos_code]", with: pos_code
  click_on "Update KRA connection"
end

When("I change the password of {string}'s KRA connection") do |name|
  visit edit_admin_kra_connection_path(kra_connection_for(name))
  fill_in "kra_connection[password]", with: "another-made-up-password"
  click_on "Update KRA connection"
end

Then('the KRA connection for {string} has status {string}') do |name, label|
  expect(KraConnection::STATUS_LABELS.fetch(kra_connection_for(name).status)).to eq(label)
end

Then('the KRA test message is {string}') do |message|
  expect(KraConnection.sole.last_test_message).to eq(message)
end

Then('there is/are {int} KRA connection(s)') do |count|
  expect(KraConnection.count).to eq(count)
end

Then("{string}'s KRA connection holds no token") do |name|
  connection = kra_connection_for(name)
  expect([connection.token, connection.token_expires_at]).to eq([nil, nil])
end

Then('CVL was called only to log in, at {string}') do |url|
  expect(cvl_kra.calls.map(&:url)).to eq([url])
  call = cvl_kra.calls.first
  expect(call.payload).to eq("username" => "webuser", "poscode" => "POS0001", "password" => KraDirectConnectionSteps::KRA_SECRETS["password"])
  expect(call.headers["api_key"]).to eq(KraDirectConnectionSteps::KRA_SECRETS["api_key"])
  expect(KraConnection.sole.token).to eq(CvlKraFake::TOKEN)
  expect(KraConnection.sole.token_expires_at).to be > 23.hours.from_now
end

Then('the token from CVL is stored encrypted') do
  raw = KraConnection.connection.select_value("SELECT token FROM kra_connections")
  expect(raw).to be_present
  expect(raw).not_to include(CvlKraFake::TOKEN)
end

Then('CVL was not called') do
  expect(cvl_kra.calls).to be_empty
end

Then("the KRA secrets are on none of the admin pages or audits of {string}'s connection") do |name|
  connection = kra_connection_for(name)
  paths = [admin_kra_connection_path(connection), edit_admin_kra_connection_path(connection), admin_kra_connections_path]
  KraDirectConnectionSteps::KRA_SECRETS.each_value do |secret|
    paths.each do |path|
      visit path
      expect(page.html).not_to include(secret), "#{path} shows a secret"
    end
    expect(connection.to_json).not_to include(secret)
    expect(connection.audits.to_json).not_to include(secret)
  end
end

Then('the KRA secrets are stored encrypted') do
  KraConnection.sole.update!(token: CvlKraFake::TOKEN)
  row = KraConnection.connection.select_one("SELECT password, api_key, aes_key, token FROM kra_connections")
  KraDirectConnectionSteps::KRA_SECRETS.merge("token" => CvlKraFake::TOKEN).each do |column, secret|
    expect(row[column]).to be_present
    expect(row[column]).not_to include(secret)
  end
end

Then("{string}'s KRA connection has POS code {string} and its saved secrets") do |name, pos_code|
  connection = kra_connection_for(name)
  expect(connection.pos_code).to eq(pos_code)
  expect(connection.attributes.slice(*KraDirectConnectionSteps::KRA_SECRETS.keys)).to eq(KraDirectConnectionSteps::KRA_SECRETS)
end

Then('the CVL log lines name the step and hold none of the KRA secrets') do
  lines = @kra_log_lines.join("\n")
  expect(lines).to include("kra_direct.request", "kra_direct.response", "step=GetToken")
  [*KraDirectConnectionSteps::KRA_SECRETS.values, CvlKraFake::TOKEN].each { |secret| expect(lines).not_to include(secret) }
end

Then('every KRA connection page and action of {string} is refused') do |name|
  connection = kra_connection_for(name)
  requests = [
    [:get, admin_kra_connections_path, {}],
    [:get, new_admin_kra_connection_path, {}],
    [:get, admin_kra_connection_path(connection), {}],
    [:get, edit_admin_kra_connection_path(connection), {}],
    [:post, admin_kra_connections_path, { kra_connection: { entity_id: connection.entity_id, username: "x" } }],
    [:patch, admin_kra_connection_path(connection), { kra_connection: { pos_code: "STOLEN" } }],
    [:post, test_connection_admin_kra_connection_path(connection), {}],
    [:delete, admin_kra_connection_path(connection), {}]
  ]
  requests.each do |method, path, params|
    page.driver.submit method, path, params
    expect(page).to have_no_content("POS0001"), "#{method.upcase} #{path} showed the connection"
    expect(page).to have_no_button("Test connection"), "#{method.upcase} #{path} was not refused"
    expect(URI.parse(page.current_url).path).not_to start_with("/admin"), "#{method.upcase} #{path} stayed in Admin"
  end
  expect(KraConnection.where(id: connection.id).pick(:pos_code)).to eq("POS0001")
  expect(KraConnection.count).to eq(1)
end
