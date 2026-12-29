# Steps for features/kyc/kyc_data_form_screens.feature and kyc_data_form_corrections.feature.
# The KYC is @ckyc_kra_kyc ("the investor has an unverified KYC with PAN ..." / "the investor has a company KYC ..."),
# its rows come from ckyc_row / kra_row (ckyc_kra_errors_steps.rb), CERSAI is the fake of cersai_ckyc_fake.rb.

module KycDataFormHelpers
  INFO_ICON = "i[aria-label='What saving does']".freeze

  # Bootstrap moves a tooltip's title into data-bs-original-title once it has started
  def tooltip_text(element)
    element["data-bs-original-title"].presence || element[:title]
  end

  def data_form
    find(".dynamic_form")
  end

  # The visible date input shows the locale's format; the hidden one carries the ISO date that is submitted
  def date_field_value
    find("input[name='kyc_data[birth_date]']", visible: :all).value
  end
end
World(KycDataFormHelpers)

# A row left by an earlier lookup that found nothing: a company's holds its date, a person's the mobile CKYC sent an OTP to
Given('the KYC has CKYC data with no record') do
  kyc = @ckyc_kra_kyc
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, status: "Failed",
                  birth_date: (kyc.birth_date if kyc.non_individual?), phone: (kyc.non_individual? ? nil : "9820012345"))
end

Given('the KYC has CKYC data with mobile {string}') do |mobile|
  kyc = @ckyc_kra_kyc
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, phone: mobile, status: "Failed")
end

# Not asked yet: a stored KRA answer is reused inside its window (KycData#kra_reuse_answer?), which these scenarios are not about
Given('the KYC has KRA data') do
  kyc = @ckyc_kra_kyc
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "kra", PAN: kyc.PAN, birth_date: kyc.birth_date)
end

When("I open the data form of the KYC's CKYC data") do
  visit edit_kyc_data_path(ckyc_row)
end

When("I open the data form of the KYC's KRA data") do
  visit edit_kyc_data_path(kra_row)
end

# The Kyc Data tab's "New CKYC Data" button passes the KYC and the source, not its date
When('I open New CKYC Data for the KYC') do
  visit new_kyc_data_path('kyc_data[investor_kyc_id]': @ckyc_kra_kyc.id, 'kyc_data[source]': "ckyc")
end

When("I open the review page of the KYC's CKYC and KRA data") do
  visit compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @ckyc_kra_kyc.id)
end

When('I set the date on the data form to {string}') do |iso_date|
  fill_in "kyc_data_birth_date", with: iso_date
end

Then('the data form shows no information banner') do
  expect(page).to have_css(".dynamic_form")
  expect(data_form).to have_no_css(".alert-info")
  expect(page).to have_no_text("Saving fetches")
end

Then('the data form button reads {string}') do |label|
  expect(data_form).to have_button(label)
end

Then('the data form has no {string} button') do |label|
  expect(data_form).to have_no_button(label)
end

Then('the icon beside the button says {string}') do |text|
  expect(tooltip_text(data_form.find(KycDataFormHelpers::INFO_ICON))).to eq(text)
end

Then('the data form asks for {string} and no mobile') do |date_label|
  expect(data_form).to have_css("label[for='kyc_data_birth_date']", text: date_label)
  expect(data_form).to have_no_field("kyc_data_phone")
  expect(data_form).to have_no_text("OTP is sent to the mobile")
end

Then('the date on the data form is {string}') do |iso_date|
  expect(date_field_value).to eq(iso_date)
end

Then('the Re-fetch CKYC Data button says {string}') do |text|
  expect(tooltip_text(find("#ckyc_data_refresh_btn"))).to eq(text)
end

# A submit the browser's own "required" would stop: sent as the page's form would send it
When('the data form is submitted with the date empty') do
  row = ckyc_row
  browser_submit :put, kyc_data_path(row), "kyc_data" => { PAN: row.PAN, birth_date: "" }
end

Then("the CKYC data's date is still {string}") do |iso_date|
  expect(ckyc_row.reload.birth_date.to_date.iso8601).to eq(iso_date)
end

Then('CERSAI was asked for the company download with the date of incorporation {string}') do |date|
  expect(cersai_ckyc.calls_to(:download_business).last.pid["AUTH_FACTOR"]).to eq(date)
end

# ── corrections feature ──

module KycDataFormHelpers
  VERIFIED_PERSON = "This KYC is verified, so its PAN can't be changed. The KYC has to be marked unverified first.".freeze

  def kra_row_for(pan)
    @ckyc_kra_kyc.kyc_datas.kra.find_by!(PAN: pan)
  end

  # Sent as the page's own form would send it, past the fields a locked form no longer lets the user edit
  def submit_data_form(row, **fields)
    browser_submit :put, kyc_data_path(row), "kyc_data" => fields.compact
  end
end

# CERSAI knows the company under its right date only: any other is the registry's "does not match"
Given('CERSAI accepts only the date of incorporation {string}') do |date|
  details = CersaiCkycFake.personal_details(CONSTI_TYPE: "02", PREFIX: "", FNAME: @ckyc_kra_kyc.full_name, LNAME: "", PAN: @ckyc_kra_kyc.PAN)
  cersai_ckyc.answer(:download_business) do |pid|
    if pid["AUTH_FACTOR"] == date
      { pid: CersaiCkycFake.record_pid(details) }
    else
      { error: "Download failed. Auth Factor does not match that registered in the KYC record" }
    end
  end
end

Given('the KYC has a downloaded CKYC record') do
  kyc = @ckyc_kra_kyc
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, birth_date: kyc.birth_date, status: "Success",
                  phone: (kyc.non_individual? ? nil : "9820012345"), external_identifier: "INHELN17011111",
                  response: { "personal_details" => { "full_name" => kyc.full_name } })
end

Given('the KYC has KRA data for the PAN {string}') do |pan|
  kyc = @ckyc_kra_kyc
  KycData.create!(entity: @entity, investor_kyc: kyc, source: "kra", PAN: pan, birth_date: kyc.birth_date)
end

When('I open the data form of the KRA data for the PAN {string}') do |pan|
  visit edit_kyc_data_path(kra_row_for(pan))
end

When('the CKYC data form is submitted with the PAN {string}') do |pan|
  row = ckyc_row
  submit_data_form(row, PAN: pan, phone: row.phone, birth_date: row.birth_date&.to_date&.iso8601)
end

When('the CKYC data form is submitted with the date {string}') do |iso_date|
  row = ckyc_row
  submit_data_form(row, PAN: row.PAN, birth_date: iso_date)
end

When('the KRA data form is submitted with the date {string}') do |iso_date|
  row = kra_row
  submit_data_form(row, PAN: row.PAN, birth_date: iso_date)
end

When('the lookup form is posted for the KYC with PAN {string} and date {string}') do |pan, iso_date|
  browser_submit :post, compare_kyc_datas_investor_kycs_path, "investor_kyc" => { id: @ckyc_kra_kyc.id, PAN: pan, birth_date: iso_date }
end

When('I fill in the mobile on the data form with {string}') do |mobile|
  fill_in "kyc_data_phone", with: mobile
end

When('the signed-in user is the investor') do
  step "I log out"
  step "I log in as the investor user"
end

Then("the KYC's date of incorporation is {string}") do |date|
  expect(@ckyc_kra_kyc.reload.birth_date.to_date).to eq(Date.parse(date))
end

Then("the KYC's PAN is still {string}") do |pan|
  expect(@ckyc_kra_kyc.reload.PAN).to eq(pan)
end

Then("the KYC's date of birth is still {string}") do |date|
  expect(@ckyc_kra_kyc.reload.birth_date.to_date).to eq(Date.parse(date))
end

Then('the KRA data for the PAN {string} has the date {string}') do |pan, date|
  expect(kra_row_for(pan).birth_date.to_date).to eq(Date.parse(date))
end

Then('the CKYC data still holds its downloaded record') do
  row = ckyc_row.reload
  expect(row.status).to eq("Success")
  expect(row.response).to be_present
end

Then('the data form shows the PAN and the date read-only with the reason {string}') do |reason|
  expect(data_form).to have_field("kyc_data_PAN", readonly: true)
  expect(data_form).to have_field("kyc_data_birth_date", disabled: true)
  expect(data_form).to have_css("#kyc_data_verified_reason", text: reason)
end

Then('the data form shows the PAN read-only and the mobile editable') do
  expect(data_form).to have_field("kyc_data_PAN", readonly: true)
  expect(data_form).to have_field("kyc_data_phone", readonly: false)
  expect(data_form).to have_no_field("kyc_data_birth_date")
end
