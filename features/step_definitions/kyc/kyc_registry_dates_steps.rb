module KycRegistryDatesHelpers
  def registry_date_or_nil(text)
    text.presence && Date.parse(text)
  end

  def expect_registry_dates(row, updated, created)
    row.reload
    expect([row.registry_updated_on, row.registry_created_on]).to eq([registry_date_or_nil(updated), registry_date_or_nil(created)])
  end

  def ckyc_search_record(reference_id, created, updated)
    CersaiCkycFake.search_record(reference_id:, number: "XXXXXXXXXX#{reference_id.last(4)}")
                  .merge("KYC_DATE" => created, "UPDATED_DATE" => updated)
  end

  def download_ckyc_record(reference_id = nil)
    service = CkycKraService.new
    row = service.fetch_ckyc_data(@ckyc_kra_kyc.reload, phone: "9820012345", create: true)
    ok, message, request_id = service.search_ckyc_data_and_send_otp(row)
    ok, message, request_id = service.choose_ckyc_record_and_send_otp(row.reload, reference_id) if reference_id
    expect(ok).to be(true), message
    @ckyc_download = service.get_ckyc_data("482913", row.reload, request_id)
  end
end
World(KycRegistryDatesHelpers)

Given('a fund with a tested KRA connection and a KYC with PAN {string} born on {string}') do |pan, dob|
  steps %(
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "#{pan}" born on "#{dob}"
    And the fund has a tested KRA connection
    And Digio's KRA fetch is being counted
  )
end

Given('a fund with CKYC and a KYC with PAN {string}') do |pan|
  steps %(
    Given an entity with a fund and an investor exists
    And CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has an unverified KYC with PAN "#{pan}"
  )
end

Given('CVL holds a record that is not validated, with status {string}') do |status|
  cvl_kra.holds(status, APP_STATUS: status[1, 2])
end

Given("CVL's inquiry gives the record dates {string}") do |fields|
  cvl_kra.inquiry_fields = fields.split(";").to_h { |pair| pair.split("=", 2).then { |key, value| [key, value.to_s] } }
end

Given("CERSAI's search finds {string} created {string} and last updated {string}") do |reference_id, created, updated|
  cersai_ckyc.finds(ckyc_search_record(reference_id, created, updated))
end

Given("CERSAI's search finds {string} created {string} and last updated {string} and {string} created {string} and last updated {string}") do |first, first_created, first_updated, second, second_created, second_updated|
  cersai_ckyc.finds(ckyc_search_record(first, first_created, first_updated), ckyc_search_record(second, second_created, second_updated))
end

Given('CERSAI refuses the next download') do
  cersai_ckyc.refuse(:validate_otp, "Invalid OTP entered")
end

When("the KRA lookup's PAN is changed to {string}") do |pan|
  kra_row.update!(PAN: pan)
end

When("the KRA lookup's date of birth is changed to {string}") do |dob|
  kra_row.update!(birth_date: Date.strptime(dob, "%d/%m/%Y"))
end

When('KRA is looked up again, ignoring the reuse window') do
  run_kra_lookup
end

When('the CKYC record of the KYC is downloaded') do
  download_ckyc_record
end

When('the CKYC record of the KYC is downloaded again') do
  download_ckyc_record
end

When('the CKYC record {string} of the KYC is picked and downloaded') do |reference_id|
  download_ckyc_record(reference_id)
end

When('a CKYC 2.0 record is saved for the KYC with a logged search dated {string}') do |date|
  search = { "success" => true, "search_response" => { "ckyc_reference_id" => "INHELN17011111", "kyc_date" => date, "updated_date" => date } }
  @ckyc_kra_kyc.kyc_datas.create!(entity: @entity, source: "ckyc", PAN: @ckyc_kra_kyc.PAN, api_version: 2, status: "Success",
                                  external_identifier: "INHELN17011111", response_data: { Time.zone.now.to_s => search },
                                  response: { "personal_details" => { "pan" => @ckyc_kra_kyc.PAN } })
end

Then('the KRA record was last updated on {string} and created on {string}') do |updated, created|
  expect_registry_dates(kra_row, updated, created)
end

Then('the CKYC record was last updated on {string} and created on {string}') do |updated, created|
  expect_registry_dates(ckyc_row, updated, created)
end

Then("the KRA lookup's status is {string}") do |status|
  expect(kra_row.reload.status).to eq(status)
end

Then("the KRA lookup's status is not {string}") do |status|
  expect(kra_row.reload.status).not_to eq(status)
end

Then('the CKYC download failed') do
  expect(@ckyc_download.first).to be(false)
end

Then('the record page shows last updated {string} and created {string}') do |updated, created|
  shown = ->(text) { text == "Not available" || text.blank? ? "Not available" : I18n.l(Date.parse(text)) }
  expect(find("[data-testid='registry-updated-on']")).to have_text(shown.call(updated), exact: true)
  expect(find("[data-testid='registry-created-on']")).to have_text(shown.call(created), exact: true)
end

Given('the KRA record was fetched before the release, so it has no dates') do
  kra_row.update_columns(registry_updated_on: nil, registry_created_on: nil)
  @kra_row_before = kra_row.reload.attributes.slice("status", "response", "updated_at")
end

When('the registry dates backfill is run as a dry run') do
  run_backfill(execute: false, doc: Rails.root.join("docs/operations/kyc_registry_dates_backfill.md"))
end

When('the registry dates backfill is run for real') do
  run_backfill(execute: true, doc: Rails.root.join("docs/operations/kyc_registry_dates_backfill.md"))
end

Then('the registry dates backfill reports {string}') do |counts|
  expect(@backfill_output).to include(counts)
end

Then("the KRA record's status, answer and last change are as they were") do
  expect(kra_row.reload.attributes.slice("status", "response", "updated_at")).to eq(@kra_row_before)
end
