# Steps moved from features/step_definitions/shared/investor.rb (2026-12-08): the ones used mostly by features under
# features/kyc/. Helpers they call stay in features/step_definitions/shared/investor.rb.

Then('There should be {string} investor kycs created') do |count|
  expect(@entity.investor_kycs.count).to eq(count.to_i)
end

Then('the investor kycs must have the data in the sheet {string}') do |file_name|
  file = File.open("./public/sample_uploads/#{file_name}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  investor_kycs = @entity.investor_kycs.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = investor_kycs[idx - 1]
    ap cc

    puts "Checking import of #{cc.full_name} #{cc.class.name}}"
    if user_data["Investing Entity"].present?
      binding.pry if cc.address != user_data["Address"]
      expect(cc.full_name).to eq(user_data["Investing Entity"])
      expect(cc.birth_date.to_date).to eq(user_data["Date Of Birth"])
      expect(cc.address).to eq(user_data["Address"])
      expect(cc.corr_address).to eq(user_data["Correspondence Address"])
      expect(cc.PAN).to eq(user_data["Pan/Tax Id"])
      expect(cc.bank_name).to eq(user_data["Bank Name"])
      expect(cc.bank_branch).to eq(user_data["Branch Name"])
      expect(cc.bank_account_number).to eq(user_data["Bank Account Number"]&.to_s)
      expect(cc.ifsc_code).to eq(user_data["Ifsc Code"]&.to_s)
      expect(cc.esign_emails).to eq(user_data["Investor Signatory Emails"])
      expect(cc.agreement_committed_amount.to_d).to eq(user_data["Agreement Committed Amount"]&.to_d) || 0
      expect(cc.agreement_unit_type).to eq(user_data["Agreement Unit Type"])
      expect(cc.import_upload_id).to eq(ImportUpload.last.id) unless user_data["Update Only"] != "Yes"
    end
    expect(cc.class.name).to eq(cc.type_from_kyc_type)
  end
end

Then('the approved investor access should receive a notification') do
  InvestorKyc.find_each do |kyc|
    kyc.investor.approved_users.each do |user|
      open_email(user.email)
      expect(current_email.subject).to eq "Request to add KYC: #{kyc.entity.name}"
    end
  end
end

Given('I fill the kyc form') do
  @temp_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
  class_name = @investor_kyc.type_from_kyc_type.underscore

  page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
    within '#custom_file_upload_pan_tax_id' do
      click_on 'Choose file'
    end
  end
  # Was sleep(2): wait for this field's upload (no-raise, like the sleep)
  wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_pan_tax_id', raise_on_timeout: false)

  fill_in("#{class_name}_full_name", with: @temp_kyc.full_name)
  fill_in("#{class_name}_PAN", with: @temp_kyc.PAN)
  fill_in("#{class_name}_birth_date", with: @temp_kyc.birth_date)
  click_on("Next")

  page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
    within '#custom_file_upload_address_proof' do
      click_on 'Choose file'
    end
  end
  # Was sleep(2): scoped, because PAN took the same file
  wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_address_proof', raise_on_timeout: false)

  fill_in("#{class_name}_address", with: @temp_kyc.address)
  fill_in("#{class_name}_corr_address", with: @temp_kyc.corr_address)
  fill_in("#{class_name}_bank_name", with: @temp_kyc.bank_name)
  fill_in("#{class_name}_bank_branch", with: @temp_kyc.bank_branch)
  fill_in("#{class_name}_bank_account_number", with: @temp_kyc.bank_account_number)
  fill_in("#{class_name}_ifsc_code", with: @temp_kyc.ifsc_code)
  # D23: Account Type now has include_blank so it must be explicitly selected
  select("Savings Account", from: "#{class_name}_bank_account_type")
  click_on("Next")
end

Then('when I upload the document for the kyc') do
  within("#docs_index") do
    click_on("Actions")
  end
  click_on("New Document")
  @document = FactoryBot.build(:document, entity: @entity, user: @entity.employees.sample)

  fill_in("document_name", with: @document.name)

  fill_in("document_tag_list", with: @document.tag_list.join(",")) if @document.tag_list.present?
  attach_file('files[]', File.absolute_path('./public/sample_uploads/investor_access.xlsx'), make_visible: true)

  # sleep(3)
  click_on("Save")
  expect(page).to have_content("successfully")
  # sleep(4)
end

Then('we get the email with error {string} and subject {string}') do |error, subject|
  @user = User.first
  # Retry until the generation job has sent it (same race as the step above).
  eventually(timeout: 20) do
    current_email = nil
    emails_sent_to(@user.email).each do |email|
      puts "#{email.subject} #{email.to} #{email.cc} #{email.bcc}"
      current_email = email if email.subject.include?(subject)
    end
    expect(current_email).not_to be_nil, "No email found for #{@user.email} with subject '#{subject}'"
    # Unescape the HTML body, as above
    expect(CGI.unescapeHTML(current_email.body.to_s)).to include error
  end
end

Given('the investor entity has no {string} permissions') do |perm|
  @investor.investor_entity.permissions.unset(perm.to_sym)
  @investor.investor_entity.save!
  ap @investor.investor_entity.permissions
end

Given('I visit the investor kyc page') do
  visit(investor_kyc_path(@investor_kyc))
end

Then('the kyc form should be sent {string} to the investor') do |flag|
  user = InvestorAccess.includes(:user).first.user
  open_email(user.email)
  if flag == "true"
    expect(current_email.subject).to include "Request to add KYC: #{@investor_kyc.entity.name}"
  else
    current_email.should be_nil
  end
end

Then('the kyc form reminder should be sent {string} to the investor') do |flag|
  user = InvestorAccess.includes(:user).first.user
  open_email(user.email)
  if flag == "true"
    expect(current_email.subject).to include "Reminder to update KYC: #{@investor_kyc.entity.name}"
  else
    current_email.should be_nil
  end
end

Then('the investor entity should have {string} permissions') do |args|
  @investor.reload
  expect(@investor.investor_entity.permissions.set?(args.to_sym)).to eq(true)
end

Then('notification should be sent {string} to the employee for kyc update') do |sent|
  user = @entity.employees.first
  open_email(user.email)
  puts "Checking email for #{user.email} sent #{sent}"

  if sent == "true"
    expect(current_email.subject).to include "KYC updated for #{@investor_kyc.full_name}"
  else
    # No "KYC updated" email. Other mail may reach the admin: since M11 (security event trail), giving the scenario's
    # user company admin emails the firm's other admins a "Security alert: Company admin role given …"
    kyc_updates = ActionMailer::Base.deliveries.select do |mail|
      Array(mail.to).include?(user.email) && mail.subject.to_s.include?("KYC updated for")
    end
    expect(kyc_updates).to be_empty
  end
end

Then('when I Send KYC reminder for the kyc') do
  # clear_emails
  visit(investor_kyc_path(@investor_kyc))
  click_on("KYC Actions")
  # Scoped to the menu: the KYC journey panel can show a "Send KYC Reminder" button too
  within("#kyc_actions + .dropdown-menu") { click_on("Send KYC Reminder") }
  click_on("Proceed")
end

# Bulk KYC actions: wait for the job's effect on the data rather than its "<action> completed" toast.
# In tests BulkActionJob runs inside the request, so the toast is broadcast before the redirected page
# has loaded and is sometimes never shown - the scenario then failed at random under load (pcuc).
def wait_for_bulk_kyc_action(seconds = 20)
  deadline = Time.zone.now + seconds
  sleep(0.25) until yield || Time.zone.now > deadline
end

Then('the bulk action should leave every kyc {string}') do |state|
  verified = state == "verified"
  wait_for_bulk_kyc_action { InvestorKyc.where(verified: !verified).none? }
  expect(InvestorKyc.where(verified: !verified).count).to eq(0), "the bulk action did not leave every KYC #{state}"
end

Then('the bulk KYC reminder emails should have gone out') do
  reminders = -> { ActionMailer::Base.deliveries.count { |mail| mail.subject.to_s.include?("Reminder to update KYC") } }
  wait_for_bulk_kyc_action { reminders.call.positive? }
  expect(reminders.call).to be_positive, "no KYC reminder email was sent by the bulk action"
end

Then('the kycs should be verified') do
  expect(InvestorKyc.where(verified: false).count).to eq(0)
end

Then('the kycs should be unverified') do
  expect(InvestorKyc.where(verified: true).count).to eq(0)
end

# Bulk Unverify matches the single UnVerify: back to "completed", not reopened for the investor
Then('the unverified kycs should be completed') do
  expect(InvestorKyc.where(submission_status: "completed").count).to eq(InvestorKyc.count)
end

Then('the kycs users should receive the kyc reminder email') do
  InvestorKyc.where(verified: false).find_each do |kyc|
    kyc.investor.investor_accesses.approved.each do |ia|
      puts "Checking email for #{ia.email} and cc #{ia.cc}"
      open_email(ia.email)
      expect(current_email.subject).to include "Reminder to update KYC: #{kyc.entity.name}"
      if ia.cc.present?
        puts "Checking CC email for #{ia.cc}"
        expect(current_email.cc).to include ia.cc
      end
    end
  end
end

Then('mock UpdateDocumentFolderPathJob job') do
  UpdateDocumentFolderPathJob.perform_now(@investor_kyc.class.name, @investor_kyc.id)
end

Then('Folder path should be present and correct') do
  expect(@investor_kyc.document_folder.full_path).to(eq(@investor_kyc.folder_path))
end
