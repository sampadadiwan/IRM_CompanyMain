# Steps for features/kyc/kyc_signed_link_lookup.feature: the KYC email link (signed_id) through the CKYC/KRA lookup.
# The KYC is @ckyc_kra_kyc ("the investor has an unverified KYC with PAN ..."), the link is the one the KYC email carries.

Given('the KYC was sent to the investor by email') do
  @ckyc_kra_kyc.update_columns(submission_status: "link_sent")
  @signed_id = InvestorKyc.signed_id_for_user(@ckyc_kra_kyc, @investor_user, expires_in: 30.days)
end

Given('the KYC was submitted by the investor') do
  @ckyc_kra_kyc.update_columns(submission_status: "completed")
end

Given('I am signed in as an investor of another firm') do
  other_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "Other LP Firm")
  @user = FactoryBot.create(:user, entity: other_entity)
  @user.add_role(:investor)
  @user.update!(curr_role: "investor")
  step "I am signed in as the current user"
end

Given("the fund has another investor's KYC") do
  other = FactoryBot.create(:investor, entity: @entity, investor_name: "Other Fund LP",
                                       investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "Other Fund LP"))
  @other_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: other, kyc_type: "individual", PAN: "ABCDE1234G", verified: false)
end

When('I open the lookup form from the email link') do
  visit(edit_investor_kyc_path(id: :shared, signed_id: @signed_id, lookup: 1))
  expect(page).to have_button("Next")
end

When('I press Next on the lookup form') do
  form_path = current_path
  click_on("Next")
  expect(page).to have_no_current_path(form_path, wait: 30)
end

When('I open the KRA step from the email link') do
  visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc, signed_id: @signed_id))
end

When('I open the KRA step with a bad link') do
  visit(download_kra_data_investor_kyc_path(id: :shared, signed_id: "#{@signed_id}x"))
end

When("I open the other KYC's KRA step with the email link") do
  visit(download_kra_data_investor_kyc_path(@other_kyc, signed_id: @signed_id))
end

When('I fill in the OTP {string} and submit') do |otp|
  fill_in("otp", with: otp)
  click_on("Submit")
end

Then('I see the link refused page') do
  expect(page).to have_text("This link has expired or is invalid")
end

Then('I am still on the email link') do
  expect(page).to have_no_current_path(new_user_session_path, ignore_query: true)
  expect(page).to have_current_path(/signed_id=/)
end

Then('the KYC has CKYC data downloaded') do
  expect(page).to have_no_field("otp", wait: 30)
  expect(@ckyc_kra_kyc.reload.ckyc_data&.status).to eq("Success")
end

# H1–H6: every in-flow link and form on a lookup screen carries the link (the KYC page, Back, Skip, the next step).
# A form may carry it in its action or, as a GET form must (a GET submit drops the action's query), in a signed_id field.
Then('every link on the page keeps the email link') do
  flow = %r{/(investor_kycs|kyc_datas)/}
  links = page.all("a[href]:not([data-bs-toggle])", visible: :all).pluck(:href).grep(flow)
              .reject { |u| u.include?("/kyc_datas/") && u.end_with?("/edit") }
  forms = page.all("form[action]", visible: :all).select { |f| f[:action].to_s.match?(flow) }
  expect(links + forms).not_to be_empty

  missing = links.reject { |u| u.include?("signed_id=") }
  missing += forms.reject { |f| f[:action].include?("signed_id=") || f.has_css?("input[name='signed_id']", visible: :all, wait: 0) }
                  .map { |f| "#{f[:method].presence || 'get'} form #{f[:action]}" }
  expect(missing).to be_empty, "links without the email link: #{missing.uniq.join(', ')}"
end
