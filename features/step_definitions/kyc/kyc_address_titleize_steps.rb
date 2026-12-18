# Addresses in title case and verification badges: features/kyc/kyc_address_titleize.feature
# Uses @ckyc_kra_kyc from "the investor has an unverified KYC with PAN ... born on ...".

ADDRESS_BACKFILL_DOC = Rails.root.join("docs/operations/kyc_address_titleize_backfill.md")

When('the KYC is saved with address {string} and correspondence address {string}') do |address, corr_address|
  kyc = registry_kyc.reload
  kyc.assign_attributes(address:, corr_address:)
  kyc.save!(validate: false)
end

Given('the KYC was stored earlier with address {string} and correspondence address {string}') do |address, corr_address|
  registry_kyc.update_columns(address:, corr_address:)
end

When('the address backfill script is run as a dry run') do
  run_backfill(execute: false, doc: ADDRESS_BACKFILL_DOC)
end

When('the address backfill script is run for real') do
  run_backfill(execute: true, doc: ADDRESS_BACKFILL_DOC)
end

Then('the KYC address is {string}') do |text|
  expect(registry_kyc.reload.address).to eq(text)
end

Then('the KYC address is still {string}') do |text|
  expect(registry_kyc.reload.address).to eq(text)
end

Then('the KYC correspondence address is {string}') do |text|
  expect(registry_kyc.reload.corr_address).to eq(text)
end

Then('the KYC correspondence address is blank') do
  expect(registry_kyc.reload.corr_address).to be_blank
end

Given('the KYC has a bank verification message {string}') do |message|
  registry_kyc.update_columns(bank_verification_status: message, bank_verified: false, bank_verification_response: { "x" => 1 },
                              bank_account_number: "1811682621", ifsc_code: "KKBK0001372")
end

Given('the KYC has a PAN verification message {string}') do |message|
  registry_kyc.update_columns(pan_verification_status: message, pan_verified: false, pan_verification_response: { "x" => 1 })
  allow_any_instance_of(InvestorKyc).to receive(:pan_card).and_return(double("pan_card", present?: true))
end

Then('the bank and PAN verification badges wrap their text') do
  kyc = registry_kyc.reload
  user = @user || @entity.employees.first
  bank = ApplicationController.render(partial: "investor_kycs/bank_verification", locals: { model: kyc, current_user: user })
  pan = ApplicationController.render(partial: "investor_kycs/pan_verification", locals: { model: kyc, current_user: user })
  [bank, pan].each do |html|
    badge = Nokogiri::HTML.fragment(html).at_css("span.badge.bg-danger")
    expect(badge["class"].split).to include("text-wrap", "mw-100")
    expect(badge.text).to include("Invalid Name needs review")
  end
end

Then('the KYC still has its verified mark') do
  expect(registry_kyc.reload.verified).to be(true)
end
