# Steps for: features/kyc/investor_kyc_ask_for_updates.feature
# (and the mobile app's request in features/mobile/mobile_data.feature)

module KycAskForUpdatesHelpers
  # The latest InvestorKycMailer#notify_kyc_change_requested email, or nil
  def kyc_update_request_mail
    ActionMailer::Base.deliveries.rfind { |mail| mail.subject.to_s.include?("has asked to update their KYC") }
  end

  # What the reader sees: tags dropped, entities decoded, spaces and line breaks squeezed
  def kyc_update_request_text
    mail = kyc_update_request_mail
    Nokogiri::HTML((mail.html_part || mail).body.decoded.force_encoding("UTF-8")).text.squish
  end
end
World(KycAskForUpdatesHelpers)

When('I open the Updates Required popup on the KYC page') do
  visit(investor_kyc_path(@investor_kyc))
  click_on("Updates Required")
  expect(page).to have_css("#askForUpdatesModal_#{@investor_kyc.id}.show")
end

Then('the KYC update message is {string}') do |message|
  expect(page).to have_field("Your message", with: message)
end

When('I type the KYC update message {string}') do |message|
  fill_in("Your message", with: message)
end

When('I send the KYC update request') do
  within("#askForUpdatesModal_#{@investor_kyc.id}") { click_on("Send Request") }
  expect(page).to have_content("Notification sent successfully")
end

Then('the fund is emailed the KYC update request {string}') do |message|
  eventually { expect(kyc_update_request_mail).to be_present }
  expect(kyc_update_request_text).to include("has requested updates/changes for KYC:")
  expect(kyc_update_request_text).to include("Message: #{message}")
end

Then('the KYC update request email is written to the fund and not to the investor') do
  staff = @entity.employees.find_by!(first_name: "FundAdmin")
  expect(kyc_update_request_mail.to).to eq([staff.email])
  expect(kyc_update_request_text).to include("Dear #{staff.full_name},").and include("View KYC")
  # The investor-facing wording, and the magic link that opens the form as the investor
  expect(kyc_update_request_text).not_to include("resubmit")
  expect(kyc_update_request_mail.encoded).not_to include("signed_id")
end

Then("the fund's in-app KYC update request has no HTML tags") do
  notification = @entity.employees.find_by!(first_name: "FundAdmin").notifications.order(:id).last
  expect(notification.message).to include("bank account")
  expect(notification.message).not_to match(/[<>]/)
end

When('I point at the KYC page help icon for {string}') do |label|
  find("span", text: /\A#{Regexp.escape(label)}\z/).find("[data-kyc-help]").hover
end

Then('the help says {string}') do |text|
  expect(page).to have_css(".tooltip", text: text)
end
