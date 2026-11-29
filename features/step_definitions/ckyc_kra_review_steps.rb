# Steps for features/misc/ckyc_kra_review.feature (per-field review U4, step indicator U1, U8 label).
# The KYC (@ckyc_kra_kyc) comes from "the investor has an unverified KYC with PAN ..." in
# ckyc_kra_errors_steps.rb.

Given('the KYC has name {string}, permanent address {string} and correspondence address {string}') do |name, perm, corr|
  @ckyc_kra_kyc.update_columns(full_name: name.presence, address: perm.presence, corr_address: corr.presence)
end

Given('the KYC has KRA data with name {string}, permanent address {string} and correspondence address {string}') do |name, perm, corr|
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "kra", PAN: @ckyc_kra_kyc.PAN,
                  birth_date: @ckyc_kra_kyc.birth_date, status: "Success",
                  response: {
                    "kyc_information" => { "status" => "Validated", "status_code" => "007" },
                    "personal_information" => { "pan_number" => @ckyc_kra_kyc.PAN, "name" => name },
                    "contact_information" => { "email_address" => "kra@example.com", "mobile_number" => "9811111111",
                                               "permanent_address" => { "address_line1" => perm },
                                               "correspondence_address" => { "address_line1" => corr } }
                  })
end

Given('the KYC has CKYC data with name {string}, permanent address {string} and correspondence address {string}') do |name, perm, corr|
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "ckyc", PAN: @ckyc_kra_kyc.PAN,
                  phone: "9820012345", status: "Success", external_identifier: "10012345678901",
                  response: { "success" => true,
                              "download_response" => { "personal_details" => {
                                "pan" => @ckyc_kra_kyc.PAN, "full_name" => name,
                                "email" => "ckyc@example.com", "mob_code" => "", "mobile_no" => "9822222222",
                                "perm_address_line1" => perm, "corr_address_line1" => corr
                              } } })
end

Then('the field review offers {string}, {string} and {string}') do |*columns|
  within("[data-testid='field-review']") do
    columns.each { |column| expect(page).to have_css("th", text: column) }
  end
end

When('I pick {string} for {string} in the field review') do |source, field|
  choose("review_#{field}_#{source}")
end

Then("the KYC's name is {string}") do |name|
  expect(@ckyc_kra_kyc.reload.full_name).to eq(name)
end

Then("the KYC's permanent address is {string}") do |address|
  expect(@ckyc_kra_kyc.reload.address).to eq(address)
end

Then("the KYC's correspondence address is {string}") do |address|
  expect(@ckyc_kra_kyc.reload.corr_address).to eq(address)
end

Then('the lookup steps show {string} as the current step') do |label|
  within("[data-testid='lookup-steps']") do
    expect(page).to have_css("li[aria-current='step']", text: label)
  end
end

Then('the lookup steps include {string}, {string}, {string} and {string}') do |*labels|
  within("[data-testid='lookup-steps']") do
    labels.each { |label| expect(page).to have_content(label) }
  end
end

When('I navigate to the new non-individual KYC page') do
  visit(investor_path(@investor))
  click_tab("KYC") # under the stakeholder page's Investment Details dropdown
  click_on("New KYC")
  click_on("Non Individual")
end

Then("the KYC's custom field {string} is {string}") do |name, value|
  expect(@ckyc_kra_kyc.reload.json_fields[name].to_s).to eq(value)
end

Then("the KYC's form type has a custom field labelled {string}") do |label|
  expect(@ckyc_kra_kyc.reload.form_type.form_custom_fields.where(label:)).to exist
end
