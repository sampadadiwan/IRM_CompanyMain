Then('the KYC page shows the stakeholder') do
  expect(page).to have_text("Stakeholder")
  expect(page).to have_css("#page_breadcrumbs a[href='#{investor_path(@investor)}']", visible: :all)
end

Then('the KYC page has no stakeholder') do
  expect(page).to have_text(@ckyc_kra_kyc.full_name)
  expect(page).to have_no_text(/stakeholder/i)
  expect(page).to have_no_css("a[href^='#{investor_path(@investor)}']")
end

Given('the KYC has no date of birth') do
  @ckyc_kra_kyc.update_columns(birth_date: nil)
end

When('I open the KYC form and press Next') do
  visit(edit_investor_kyc_path(@ckyc_kra_kyc))
  click_on("Next", match: :first)
end

Then('the date of birth is marked as needed') do
  expect(page).to have_text("Please correct the errors on the form before proceeding.")
  expect(page).to have_css(".form-group.field_with_errors input[data-locale-date-target='display']", visible: :all)
  expect(@ckyc_kra_kyc.reload.birth_date).to be_nil
end
