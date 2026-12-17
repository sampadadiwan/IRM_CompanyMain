module CkycServerPerClientSteps
  def registry_connection_for(name, kind)
    kind == "CKYC" ? ckyc_connection_for(name) : kra_connection_for(name)
  end

  def create_connection_on_server(name, kind, ip, status)
    entity = ckyc_fund(name)
    connection = if kind == "CKYC"
                   CkycConnection.create!(entity:, environment: "live", server_ip: ip, **ckyc_test_signing_pair)
                 else
                   FactoryBot.create(:kra_connection, entity:, server_ip: ip)
                 end
    connection.update_columns(status: connection.class::STATUS_LABELS.invert.fetch(status))
  end
end
World(CkycServerPerClientSteps)

Given(/^"([^"]*)" has a (CKYC|KRA) connection on server "([^"]*)" that is "([^"]*)"$/) do |name, kind, ip, status|
  create_connection_on_server(name, kind, ip, status)
end

Given('{string} already shares server {string} from before this change') do |name, ip|
  create_connection_on_server(name, "CKYC", "10.0.9.9", "Connected")
  ckyc_connection_for(name).update_columns(server_ip: ip)
end

Given(/^"([^"]*)" has a (CKYC|KRA) connection from before servers were recorded, that is "([^"]*)"$/) do |name, kind, status|
  rows = [CkycConnection, KraConnection].map { |model| model.where(entity_id: ckyc_fund(name).id) }
  rows.each { |scope| scope.update_all(server_ip: "10.0.9.9") }
  create_connection_on_server(name, kind, "10.0.9.9", status)
  rows.each { |scope| scope.update_all(server_ip: nil) }
end

When('the server backfill runs with the environment\'s proxy at {string}') do |url|
  require Rails.root.glob("db/migrate/*_add_server_ip_to_registry_connections.rb").sole.to_s
  before = ENV.fetch("CKYC_EGRESS_PROXY", nil)
  ENV["CKYC_EGRESS_PROXY"] = url
  migration = AddServerIpToRegistryConnections.new
  migration.suppress_messages { migration.fill_server_ips }
ensure
  ENV["CKYC_EGRESS_PROXY"] = before
end

When('I save a direct CKYC connection for {string} with server IP {string}') do |name, ip|
  fund = ckyc_fund(name)
  visit new_admin_ckyc_connection_path
  select fund.name, from: "ckyc_connection[entity_id]"
  select CkycConnection::ENVIRONMENT_LABELS.fetch("uat"), from: "ckyc_connection[environment]"
  pair = ckyc_test_signing_pair
  fill_in "ckyc_connection[signing_private_key]", with: pair[:signing_private_key]
  fill_in "ckyc_connection[signing_cert_pem]", with: pair[:signing_cert_pem]
  fill_in "ckyc_connection[server_ip]", with: ip
  click_on "Create CKYC connection"
end

When('I save a KRA connection for {string} with server IP {string}') do |name, ip|
  fund = ckyc_fund(name)
  visit new_admin_kra_connection_path
  select fund.name, from: "kra_connection[entity_id]"
  select "Live", from: "kra_connection[environment]"
  fill_in "kra_connection[username]", with: "webuser"
  fill_in "kra_connection[pos_code]", with: "POS0001"
  KraDirectConnectionSteps::KRA_SECRETS.each { |field, value| fill_in "kra_connection[#{field}]", with: value }
  fill_in "kra_connection[server_ip]", with: ip
  click_on "Create KRA connection"
end

When(/^I change the server of "([^"]*)"'s (CKYC|KRA) connection to "([^"]*)"$/) do |name, kind, ip|
  connection = registry_connection_for(name, kind)
  model = kind.downcase
  visit send(:"edit_admin_#{model}_connection_path", connection)
  fill_in "#{model}_connection[server_ip]", with: ip
  click_on "Update #{kind} connection"
end

When("I save {string}'s CKYC connection without changing anything") do |name|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  click_on "Update CKYC connection"
end

When("they submit server IP {string} for {string}'s connections") do |ip, name|
  fund = ckyc_fund(name)
  page.driver.submit :post, admin_ckyc_connections_path,
                     { ckyc_connection: { entity_id: fund.id, environment: "live", server_ip: ip, **ckyc_test_signing_pair } }
  page.driver.submit :patch, admin_kra_connection_path(kra_connection_for(name)), { kra_connection: { server_ip: ip } }
end

Then(/^"([^"]*)"'s (CKYC|KRA) connection is on server "([^"]*)"$/) do |name, kind, ip|
  expect(registry_connection_for(name, kind).server_ip).to eq(ip)
end

Then(/^"([^"]*)"'s (CKYC|KRA) connection has status "([^"]*)"$/) do |name, kind, label|
  connection = registry_connection_for(name, kind)
  expect(connection.class::STATUS_LABELS.fetch(connection.status)).to eq(label)
end

Then(/^the move of "([^"]*)"'s (CKYC|KRA) connection from "([^"]*)" to "([^"]*)" is audited$/) do |name, kind, from, to|
  changes = registry_connection_for(name, kind).audits.map(&:audited_changes)
  expect(changes.filter_map { |change| change["server_ip"] }).to include([from, to])
end

module CkycServerRoutingSteps
  def recording_requests
    @http_opens ||= []
    opens = @http_opens
    down = -> { @server_down }
    allow(Net::HTTP).to receive(:new).and_wrap_original do |original, *args, &block|
      opens << { host: args[0], proxy: args[2], port: args[3] }
      original.call(*args, &block).tap do |http|
        allow(http).to receive(:start).and_raise(Errno::ECONNREFUSED) if down.call && args[2] == down.call
      end
    end
    yield
  end

  def kyc_of_fund(name)
    @fund_kycs ||= {}
    @fund_kycs[name] ||= begin
      entity = ckyc_fund(name)
      investor = FactoryBot.create(:investor, entity:, investor_entity: FactoryBot.create(:entity, entity_type: "Investor"))
      FactoryBot.create(:investor_kyc, entity:, investor:, kyc_type: "individual", PAN: "ABCDE1234F",
                                       birth_date: Date.new(1985, 8, 16), verified: false)
    end
  end

  def run_ckyc_search(name)
    service = CkycKraService.new
    row = service.fetch_ckyc_data(kyc_of_fund(name), phone: "9820012345", create: true)
    recording_requests { @search_result = service.search_ckyc_data_and_send_otp(row) }
  end

  def run_kra_fetch(name)
    service = CkycKraService.new
    row = service.fetch_kra_data(kyc_of_fund(name), create: true)
    recording_requests { @kra_result = service.get_kra_data(row, force: true) }
  end
end
World(CkycServerRoutingSteps)

Given("the environment's proxy setting is {string}") do |url|
  @proxy_setting_before = [ENV.fetch("CKYC_EGRESS_PROXY", nil)]
  ENV["CKYC_EGRESS_PROXY"] = url
end

After('@ckyc-http') do
  ENV["CKYC_EGRESS_PROXY"] = @proxy_setting_before.first if @proxy_setting_before
end

Given(/^"([^"]*)"'s (CKYC|KRA) connection has lost its server$/) do |name, kind|
  registry_connection_for(name, kind).update_columns(server_ip: nil)
end

Given('the server {string} refuses connections') do |ip|
  @server_down = ip
end

When('a CKYC search runs for {string}') do |name|
  run_ckyc_search(name)
end

When('a KRA lookup runs for {string}') do |name|
  if kra_connection_for(name)&.server_ip.blank?
    ckyc_fund(name).entity_setting.update!(kra_service_provider: "CDSL")
    fake_kra(json_answer(kra_spec_sample_answer(pan: kyc_of_fund(name).PAN)))
  end
  run_kra_fetch(name)
end

When('the CKYC connection of {string} is tested') do |name|
  recording_requests { Ckyc::ConnectionTest.call(ckyc_connection_for(name)) }
end

When('the KRA connection of {string} is tested') do |name|
  recording_requests { Kra::Cvl::ConnectionTest.call(kra_connection_for(name)) }
end

Then('every request to {string} was opened through {string} port {int}') do |host, proxy, port|
  opened = @http_opens.select { |open| open[:host] == host }
  expect(opened).not_to be_empty
  expect(opened.map { |open| [open[:proxy], open[:port]] }.uniq).to eq([[proxy, port]])
end

Then('no request left for {string}') do |host|
  expect(Array(@http_opens).pluck(:host)).not_to include(host)
end

Then('the search is refused with {string}') do |message|
  expect(@search_result[0]).to be(false)
  expect(@search_result[1]).to include(message)
end

Then('the search fails because the registry is not responding') do
  expect(@search_result[0]).to be(false)
  expect(@search_result[1]).to include("The CKYC registry isn't responding right now")
end

Then("the search finds the investor's record") do
  expect(@search_result[0]).to be(true), @search_result.inspect
end

Then('the KRA lookup was answered by Digio') do
  expect(registry_calls[:api_get_kra_pan_response]).to eq(1)
end
