Given('the investor has a company KYC {string} with PAN {string} incorporated on {string}') do |name, pan, date|
  step %(the investor has a company KYC "#{name}" with PAN "#{pan}")
  @ckyc_kra_kyc.update_columns(birth_date: Date.strptime(date, "%d/%m/%Y"))
end

Given('that company KYC has no date of incorporation') do
  @ckyc_kra_kyc.update_columns(birth_date: nil)
end

Given("Digio's CKYC get_otp answers with the company's record {string}") do |name|
  record = ckyc_v1_download_answer(first_name: name, last_name: "", pan: @ckyc_kra_kyc&.PAN || "AAACK1234F")
  record[:personal_details].merge!(identification_type: "LEGAL_ENTITY", constitution_type: "Private Limited Company", prefix: "")
  @digio_ckyc.answer("get_otp", record)
end

Then('the new non-individual KYC form asks for the date of incorporation and no mobile') do
  expect(page).to have_field("non_individual_kyc_birth_date")
  expect(page).to have_no_field("non_individual_kyc_phone")
end

Then('the connection page lists only the signing certificate') do
  within("#ckyc_certificates") do
    expect(page).to have_css("#cert_signing")
    expect(page).to have_no_css("#cert_encryption")
    expect(page).to have_no_css("#cert_mtls")
  end
end

When('I open the edit form of the CKYC connection for {string}') do |name|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
end

Then('the connection form offers only the signing certificate') do
  expect(page).to have_field("ckyc_connection[signing_cert_pem]")
  expect(page).to have_no_field("ckyc_connection[encryption_cert_pem]")
  expect(page).to have_no_field("ckyc_connection[mtls_cert_pem]")
end
