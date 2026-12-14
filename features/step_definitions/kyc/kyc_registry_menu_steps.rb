When("I open the KYC's page from the email link") do
  visit(investor_kyc_path(@ckyc_kra_kyc, signed_id: @signed_id))
end

Then('the KYC Actions menu has {string}') do |label|
  expect(page).to have_link(label, visible: :all)
end

Then('the KYC Actions menu has no {string}') do |label|
  expect(page).to have_text(@ckyc_kra_kyc.full_name)
  expect(page).to have_no_link(label, visible: :all)
end

Then('the KYC page has no KYC Actions menu') do
  expect(page).to have_text(@ckyc_kra_kyc.full_name)
  expect(page).to have_no_button("KYC Actions", visible: :all)
end

Given('the investor left a CKYC lookup at the OTP two hours ago') do
  row = ckyc_kra_svc.fetch_ckyc_data(@ckyc_kra_kyc, phone: "9876543210", create: true)
  row.update_columns(status: "OTP Sent", otp_sent_at: 2.hours.ago, otp_resend_count: 1)
end

When('I open the KYC form from the email link') do
  visit(edit_investor_kyc_path(id: :shared, signed_id: @signed_id))
end

When('I open the KYC form') do
  visit(edit_investor_kyc_path(@ckyc_kra_kyc))
end

Then('the KYC has no CKYC record') do
  expect(@ckyc_kra_kyc.kyc_datas.ckyc).to be_empty
end
