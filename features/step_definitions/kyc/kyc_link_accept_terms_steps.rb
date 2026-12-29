# Steps for features/kyc/kyc_link_accept_terms.feature, and the KPI link scenario in portco_kpi_workflow.feature.
# @terms_user is the person accepting; the link itself comes from kyc_signed_link_steps.rb.

Given('the investor is a new user who has not accepted the terms') do
  @terms_user = @investor_user
  # sign_in_count 1 + system_created is what shows the Reset Password banner (User#reset_password?)
  @terms_user.update_columns(accept_terms: false, accepted_terms_on: nil, system_created: true, sign_in_count: 1)
end

Given('the portco user has not accepted the terms') do
  @terms_user = @portco_user
  @terms_user.update_columns(accept_terms: false, accepted_terms_on: nil)
end

Given('I am signed in as the new investor') do
  @user = @terms_user
  step "I am signed in as the current user"
  # Signing in counts as one more visit; keep them on their first
  @terms_user.update_columns(sign_in_count: 1)
end

When('I open the full KYC form from the email link') do
  visit(edit_investor_kyc_path(id: :shared, signed_id: @signed_id, skip_doc_first: true))
  expect(page).to have_css("#accept_terms_prompt")
end

When('I open my KYC list') do
  visit(investor_kycs_path)
  expect(page).to have_css("#accept_terms_prompt")
end

When("I type {string} as the KYC's full name") do |name|
  find("input[name$='[full_name]']").fill_in(with: name)
end

When("the investor's account is deactivated") do
  @terms_user.update_columns(active: false)
end

When('I accept the terms in the popup') do
  within("#accept_terms_prompt") { click_on("Terms and Conditions") }
  within("#termsModal.show") { click_on("Accept") }
  expect(page).to have_no_css("#termsModal.show")
end

Then('the terms banner is gone and the acceptance is saved') do
  expect(page).to have_no_css("#accept_terms_prompt")
  expect(@terms_user.reload.accept_terms).to be(true)
  expect(@terms_user.accepted_terms_on).to be_present
end

Then('the terms are still not accepted') do
  expect(page).to have_css("#accept_terms_prompt")
  expect(@terms_user.reload.accept_terms).to be(false)
end

Then("the KYC's full name field still says {string}") do |name|
  expect(find("input[name$='[full_name]']").value).to eq(name)
end

Then('I am still on my KYC list') do
  expect(page).to have_current_path(investor_kycs_path)
end
