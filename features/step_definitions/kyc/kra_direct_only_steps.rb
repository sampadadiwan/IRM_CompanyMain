module KraDirectOnlyHelpers
  KRA_NOT_SET_UP_TEXT = "KRA isn't set up for this fund yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account.".freeze

  def digio_kra_requests
    @digio_kra_requests ||= []
  end

  def expect_refused_as_not_set_up
    row = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc.reload, create: true).reload
    expect(ckyc_kra_svc.get_kra_data(row, force: true)).to eq([false, KRA_NOT_SET_UP_TEXT])
    expect(cvl_kra.calls).to be_empty
    expect(digio_kra_requests).to be_empty
  end
end
World(KraDirectOnlyHelpers)

Given('any KRA request to Digio is recorded') do
  cvl_kra
  requests = digio_kra_requests
  WebMock.stub_request(:any, %r{/kra/}).to_return do |request|
    requests << request.uri.to_s
    { status: 200, body: { kyc_information: { status: "Validated", status_code: "007" } }.to_json }
  end
end

Given("the fund's KRA connection has no server") do
  fund_kra_connection.update_columns(server_ip: nil)
end

Given("the fund's KRA connection is {string}") do |label|
  fund_kra_connection.update_columns(status: KraConnection::STATUS_LABELS.invert.fetch(label))
end

Given('the KYC was born on {string}') do |date|
  @ckyc_kra_kyc.update_columns(birth_date: Date.parse(date))
end

Given('the KYC has a KRA record fetched through Digio {int} days ago') do |days|
  address = { "address_line1" => "12 Lake View", "city" => "Mumbai", "state" => "Maharashtra", "country" => "India", "pin_code" => "400053" }
  @digio_answer = { "kyc_information" => { "status" => "Validated", "status_code" => "007" },
                    "personal_information" => { "pan_number" => @ckyc_kra_kyc.PAN, "name" => "RAHUL K MEHTA" },
                    "contact_information" => { "permanent_address" => address, "correspondence_address" => address } }
  row = KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "kra", PAN: @ckyc_kra_kyc.PAN,
                        birth_date: @ckyc_kra_kyc.birth_date, status: "Success", response: @digio_answer)
  row.update_columns(updated_at: days.days.ago)
end

Then('a KRA lookup is refused as not set up') do
  expect_refused_as_not_set_up
end

Then("a KRA lookup is refused as not set up while the fund's connection is {string}") do |label|
  fund_kra_connection.update_columns(status: KraConnection::STATUS_LABELS.invert.fetch(label))
  expect_refused_as_not_set_up
end

Then('a KRA lookup in production is refused as not set up') do
  row = ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true).reload
  allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
  result = ckyc_kra_svc.get_kra_data(row)
  RSpec::Mocks.space.proxy_for(Rails).reset
  expect(result).to eq([false, KraDirectOnlyHelpers::KRA_NOT_SET_UP_TEXT])
  expect(cvl_kra.calls).to be_empty
  expect(digio_kra_requests).to be_empty
end

Then('no KRA request went to Digio') do
  expect(digio_kra_requests).to be_empty
end

Then('neither CVL nor Digio was asked') do
  expect(cvl_kra.calls).to be_empty
  expect(digio_kra_requests).to be_empty
end

Then('the KRA row has no status and no answer') do
  expect([kra_row.reload.status.presence, kra_row.response]).to eq([nil, nil])
end

When('I force a KRA re-fetch') do
  page.driver.submit :put, refresh_kyc_data_path(kra_row, force: 1), {}
end

Then('the saved KRA record is unchanged and still {int} days old') do |days|
  row = kra_row.reload
  expect([row.status, row.response]).to eq(["Success", @digio_answer])
  expect(row.updated_at).to be_within(1.hour).of(days.days.ago)
end

Then('verifying PAN {string} calls Digio') do |pan|
  request = WebMock.stub_request(:post, "#{KycVerify::BASE_URL}/v3/client/kyc/fetch_id_data/PAN").to_return(body: "{}")
  KycVerify.new.send(:api_verify_pan_exists, pan)
  expect(request).to have_been_made.once
end

Then('verifying a bank account calls Digio') do
  request = WebMock.stub_request(:post, "#{KycVerify::BASE_URL}/client/verify/bank_account").to_return(body: "{}")
  KycVerify.new.verify_bank("Rahul Mehta", "1234567890", "HDFC0000001")
  expect(request).to have_been_made.once
end

Given('KRA is off for the entity and it has no FI code, KRA service provider or KRA connection') do
  @entity.kra_connection&.destroy!
  @entity.entity_setting.update_columns(fi_code: nil, kra_service_provider: nil)
  @entity.reload
  @entity.permissions.unset(:enable_kra)
  @entity.save!
end

Then('KRA can be switched on for the entity') do
  @entity.reload.permissions.set(:enable_kra)
  expect(@entity.save).to be(true), @entity.errors.full_messages.to_sentence
  expect(@entity.reload.permissions.enable_kra?).to be(true)
end

Then('the admin form for the entity has no KRA service provider field') do
  role = Role.find_or_create_by!(name: "super")
  ActiveRecord::Base.connection.execute(
    ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", @user.id, role.id])
  )
  visit(edit_admin_entity_path(@entity))
  expect(page).to have_content("Fi code")
  expect(page).to have_no_content("KRA service provider")
  expect(page).to have_no_css("[name*='kra_service_provider']", visible: :all)
end
