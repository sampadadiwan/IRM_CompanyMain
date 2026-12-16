module CkycConnectionAccessSteps
  def ckyc_fund_admin(first_name, fund)
    user = FactoryBot.create(:user, first_name:, entity: ckyc_fund(fund))
    user.add_role(:company_admin)
    user
  end

  def ckyc_session_for(user)
    integration_sign_in(ActionDispatch::Integration::Session.new(Rails.application), user)
  end
end
World(CkycConnectionAccessSteps)

Given('{string} is an admin of {string}') do |first_name, fund|
  (@ckyc_fund_admins ||= {})[first_name] = ckyc_fund_admin(first_name, fund)
end

Given('the CapHive super user {string} has a session') do |first_name|
  @ckyc_session = ckyc_session_for(ckyc_super_user(first_name))
end

Given('CapHive support is signed in as Meera') do
  @ckyc_session = impersonation_session_for(@ckyc_fund_admins.fetch("Meera"))
end

When('Anil opens Admin, CKYC connections') do
  @ckyc_session = ckyc_session_for(@ckyc_fund_admins.fetch("Anil"))
  @ckyc_session.get "/admin/ckyc_connections"
end

When('support opens Admin, CKYC connections as Meera') do
  @ckyc_session.get "/admin/ckyc_connections"
end

When('Anil posts Test connection for {string} by its address') do |name|
  @ckyc_session.post "/admin/ckyc_connections/#{ckyc_connection_for(name).id}/test_connection"
end

Then('the CKYC admin request was refused') do
  response = @ckyc_session.response
  expect(response).to be_redirect
  expect(redirect_path_of(response)).not_to start_with("/admin")
  expect(response.body).not_to include("Acme Capital")
end

When("Priya sends an update of {string}'s CKYC connection that also sets its status, counter, alert date and fund") do |name|
  connection = ckyc_connection_for(name)
  @ckyc_session.patch "/admin/ckyc_connections/#{connection.id}",
                      params: { ckyc_connection: { status: "connected", request_number: 99, setup_alerted_on: "2026-12-01",
                                                   entity_id: ckyc_fund("Beta Ventures").id } }
  expect(@ckyc_session.response.status).to be < 500
end

Then("{string}'s CKYC connection has status {string}, request number {int} and no setup alert date") do |name, status, number|
  connection = CkycConnection.find_by!(entity_id: ckyc_fund(name).id)
  expect(connection.status).to eq(status)
  expect(connection.request_number).to eq(number)
  expect(connection.setup_alerted_on).to be_nil
end

When('Priya replaces the signing key of {string} with {string} while the request log is captured') do |name, pair|
  @ckyc_logged = []
  capture = ->(*, payload) { @ckyc_logged << payload[:params].to_s }
  ActiveSupport::Notifications.subscribed(capture, "process_action.action_controller") do
    @ckyc_session.patch "/admin/ckyc_connections/#{ckyc_connection_for(name).id}",
                        params: { ckyc_connection: { signing_private_key: CersaiCkycFixtures.key_pem(pair), signing_cert_pem: CersaiCkycFixtures.cert_pem(pair) } }
  end
end

Then('the captured request log shows the key as filtered') do
  logged = @ckyc_logged.join("\n")
  expect(logged).to include("signing_private_key", "[FILTERED]")
  expect(logged).not_to include("PRIVATE KEY")
  expect(logged).not_to include(CersaiCkycFixtures.key_pem("fund-test").lines[5].strip)
end

Given("{string}'s CKYC connection is live and Connected") do |name|
  ckyc_connection_for(name).update_columns(environment: "live", status: "connected")
end

When('a KYC of {string} is searched in CKYC') do |name|
  entity = ckyc_fund(name)
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "Ravi Iyer")
  investor = FactoryBot.create(:investor, entity:, investor_entity:)
  kyc = FactoryBot.create(:investor_kyc, entity:, investor:, kyc_type: "individual", PAN: "ABCDE1234F", verified: false)
  service = CkycKraService.new
  service.search_ckyc_data_and_send_otp(service.fetch_ckyc_data(kyc, phone: "9820012345", create: true))
end

Then('every request to CERSAI was signed with {string} for FI code {string}') do |pair, fi_code|
  expect(cersai_ckyc.calls).not_to be_empty
  expect(cersai_ckyc.calls.map { |call| [call.pair, call.fi_code] }.uniq).to eq([[pair, fi_code]])
end

Then("{string}'s CKYC connection has used request numbers") do |name|
  expect(ckyc_connection_for(name).request_number).to be_positive
end

Then("{string}'s CKYC connection has used no request numbers") do |name|
  expect(ckyc_connection_for(name).request_number).to eq(0)
end
