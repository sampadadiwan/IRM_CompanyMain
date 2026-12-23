# Steps for: features/kyc/investor_kyc_reopen.feature

Given("the KYC's submission_status is {string}") do |status|
  @investor_kyc.update!(submission_status: status, submitted_at: 1.day.ago)
end

# What InvestorKycsController#send_notification keeps on the KYC
Given('the investor asked for changes to the KYC with {string}') do |message|
  KycUpdateRequest.record(@investor_kyc, user: @investor.investor_entity.employees.first, message:)
end

Given("I log in as the KYC's investor") do
  step %(I log in with email "#{@investor.investor_entity.employees.first.email}")
end

Then('the KYC update request says {string}') do |text|
  expect(page).to have_css("#kyc_update_request", text:)
end

Then('the KYC page shows no update request') do
  expect(page).to have_css("#investor_kyc_toggle_verified_btn")
  expect(page).to have_no_css("#kyc_update_request")
end

When("I re-open the KYC from the investor's request with message {string}") do |message|
  within("#kyc_update_request") { click_on("Re-open KYC") }
  within("#reopenKycModal.show") do
    expect(page).to have_content("Verification is removed")
    fill_in("Message to the investor", with: message)
    click_on("Re-open KYC")
  end
end

When('I open the Re-open KYC popup') do
  find("#investor_kyc_reopen_btn").click
  expect(page).to have_css("#reopenKycModal.show")
end

Then('the Re-open KYC popup does not say {string}') do |text|
  expect(find("#reopenKycModal")).to have_no_content(text)
end

When('I confirm Re-open KYC') do
  within("#reopenKycModal") { click_on("Re-open KYC") }
end

Then('the KYC is open for the investor with an email') do
  expect(page).to have_content("KYC re-opened. The investor has been emailed")
  expect(@investor_kyc.reload).to have_attributes(verified: false, verified_by_id: nil, submission_status: "link_sent",
                                                  completed_by_investor: false, submitted_at: nil)
end

Then('the investor is emailed {string} with a link to the form') do |message|
  emails = @investor.investor_entity.employees.pluck(:email)
  mail = nil
  eventually do
    mail = ActionMailer::Base.deliveries.rfind { |sent| sent.subject.to_s.include?("is open for changes") }
    expect(mail).to be_present
  end
  expect(emails).to include(*mail.to)
  body = (mail.html_part || mail).body.decoded
  expect(body).to include(message).and include("signed_id")
end

Then('the investor can open the KYC form') do
  visit(edit_investor_kyc_path(@investor_kyc))
  expect(page).to have_css("form.wizard_form")
end

Then('there is no Re-open KYC button') do
  expect(page).to have_no_button("Re-open KYC", visible: :all)
end

When('I dismiss the KYC update request') do
  within("#kyc_update_request") { click_on("Dismiss") }
  expect(page).to have_content("Request dismissed")
end

Then('the UnVerify popup says {string}') do |text|
  expect(page).to have_css("#confirmModal", text:)
end

When('I click on Proceed in the UnVerify popup') do
  within("#confirmModal") { click_on("Proceed") }
end

Then('there is no Request Updates button') do
  expect(page).to have_css("#investor_kyc_reopen_btn")
  expect(page).to have_no_button("Request Updates")
end

When('I untick the email to the investor') do
  uncheck("Email the investor a link")
end

Then('the KYC is open for the investor without an email') do
  expect(page).to have_content("KYC re-opened. It can be edited and sent again.")
  expect(@investor_kyc.reload).to have_attributes(verified: false, verified_by_id: nil, submission_status: "draft_saved",
                                                  completed_by_investor: false, submitted_at: nil)
  emails = @investor.investor_entity.employees.pluck(:email)
  expect(ActionMailer::Base.deliveries.select { |mail| mail.to.intersect?(emails) }).to be_empty
end

# Thousands of older verified KYCs look like this: submission_status was added later and never filled in for them
Given('the KYC was verified before submission_status existed') do
  @investor_kyc.update_columns(submission_status: "not_sent", verified: true, completed_by_investor: false)
end

Then('the KYC page shows the status {string}') do |status|
  expect(page).to have_css(".list-group-item", text: /KYC Status\s*#{status}/)
end

# Not a company admin and not an approver: can open the KYC, nothing else
Given('the user {string} can only read KYCs') do |email|
  user = User.find_by!(email:)
  user.remove_role(:company_admin)
  user.extended_permissions.set(:investor_kyc_read)
  user.save!
end

# Jobs run inline in the suite, so every email is out once the page confirms the request
Then('the KYC update request is emailed only to {string}') do |email|
  eventually { expect(kyc_update_request_mail).to be_present }
  sent = ActionMailer::Base.deliveries.select { |mail| mail.subject.to_s.include?("has asked to update their KYC") }
  expect(sent.map { |mail| [mail.to, mail.cc] }).to eq([[[email], nil]])
end

Then('no email has the subject {string}') do |subject|
  expect(ActionMailer::Base.deliveries.map(&:subject).grep(/#{Regexp.escape(subject)}/)).to be_empty
end

When('I send Request Updates with message {string}') do |message|
  click_on("Request Updates")
  within("#requestUpdatesModal.show") do
    find("textarea[name='message']").set(message)
    find("[type='submit']").click
  end
  expect(page).to have_content("Update request sent to investor")
end

# The firm's wording is the body of the "custom notification with placeholders" step
Then('the {string} email to the investor has the firm\'s wording and {string}') do |subject, message|
  mail = nil
  eventually do
    mail = ActionMailer::Base.deliveries.rfind { |sent| sent.subject.to_s.include?(subject) }
    expect(mail).to be_present
  end
  expect(@investor.investor_entity.employees.pluck(:email)).to include(*mail.to)
  body = (mail.html_part || mail).body.decoded
  # As the investor reads it: in the HTML a name like O'Conner is written with an escaped apostrophe
  expect(Nokogiri::HTML(body).text).to include("KYC for #{@investor_kyc.full_name}").and include(message)
  expect(body).to include("signed_id")
end
