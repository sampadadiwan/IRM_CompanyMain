  Given('I initiate creating InvestorKyc {string}') do |args|
    @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
    key_values(@investor_kyc, args)
    puts "\n########### KYC ############"
    puts @investor_kyc.to_json

    visit(investor_kycs_path)
    click_on("New KYC")
    click_on("Individual")
    # No sleep(2): the next step's fill_in/select wait for the KYC form to render
  end

Then('the investor kycs must have the data in the sheet') do
  file = File.open("./public/sample_uploads/investor_kycs.xlsx", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

investor_kycs = @entity.investor_kycs.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row


    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    kyc = investor_kycs[idx-1]
    puts "Checking import of #{kyc.investor.investor_name}"
    expect(kyc.investor.investor_name).to eq(user_data["Investor"].strip)
    expect(kyc.full_name).to eq(user_data["Investing Entity"]&.strip)
    expect(kyc.PAN).to eq(user_data["Pan"]&.strip)
    expect(kyc.address).to eq(user_data["Address"].strip)
    expect(kyc.corr_address).to eq(user_data["Correspondence Address"]&.strip)
    expect(InvestorKyc.kyc_types[kyc.kyc_type]).to eq(user_data["Kyc Type"].strip)
    expect(kyc.custom_fields["residency"]).to eq(user_data["Residency"]&.strip)
    expect(kyc.birth_date.to_date).to eq(user_data["Date Of Birth"].to_date)
    expect(kyc.bank_name).to eq(user_data["Bank Name"].strip)
    expect(kyc.bank_account_number).to eq(user_data["Bank Account Number"].to_s.strip)
    expect(kyc.bank_account_type).to eq(user_data["Account Type"].strip)
    expect(kyc.ifsc_code).to eq(user_data["Ifsc Code"].strip)
    expect(kyc.verified).to eq((user_data["Verified"]&.strip&.downcase == "yes" || user_data["Verified"]&.strip&.downcase == "true"))

    if user_data["Form Tag"].present?
      form_type = @entity.form_types.where(name: kyc.type, tag: user_data["Form Tag"].strip).last
      puts "Checking form type for #{kyc.investor.investor_name} with tag #{user_data["Form Tag"].strip} #{form_type&.name}"
      puts "FCF: " + form_type.form_custom_fields.pluck(:name).to_s if form_type
      expect(kyc.form_type).to eq(form_type)
    else
      form_type = @entity.form_types.where(name: kyc.type).last
      puts "Checking form type for #{kyc.investor.investor_name} with no tag #{form_type&.name}"
      puts "FCF: " + form_type.form_custom_fields.pluck(:name).to_s if form_type
      expect(kyc.form_type).to eq(form_type)
    end
  end
end

Given('there is a FormType {string} with custom fields {string}') do |form_type_args, custom_field_names|
  form_type = FormType.new
  key_values(form_type, form_type_args)
  form_type = FormType.where(entity: @entity, name: form_type.name, tag: form_type.tag).first_or_create

  puts "\n########### FormType ############"
  puts form_type.to_json
  custom_field_names.split(',').each do |name|
    form_type.form_custom_fields.create!(name: name.strip, field_type: "TextField", required: false)
  end
end

Then('there are {string} records for the form type {string}') do |count, name|
  expect(FormType.where(name: name, entity_id: @entity.id).count).to eq(count.to_i)
end

When('I navigate to the new {string} KYC page') do |kyc_type|
  @kyc_type = kyc_type
  visit(investor_kycs_path)
  click_on("New KYC")
  click_on(kyc_type)
end

Then('I get the error that StakeHolder cant be blank') do
  click_on("Close")
  expect(page).to have_content("Stakeholder")
  expect(page).to have_content("can't be blank")
end

Then('I select the investor for the KYC') do
  @investor ||= Investor.last
  @kyc_type ||= "Individual"
  class_name = "#{@kyc_type.underscore}_kyc"
  select(@investor.investor_name, from: "#{class_name}_investor_id")
end


Then('I should see the documents attached to the correct kycs') do
  file = File.open("./public/sample_uploads/import_kyc_docs/index.xlsx", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    kyc = @entity.investor_kycs.where(full_name: user_data["Investing Entity"]&.strip, PAN: user_data["Pan/Tax Id"]&.strip).first
    document = kyc.documents.find_by(name: user_data["Document Name"].strip)
    expect(document).not_to be_nil, "Document #{user_data['Document Name']} not found for KYC of Investor #{user_data['Investing Entity']}"

    puts "Verified document #{document.name} for KYC of Investor #{user_data['Investor']}"
  end
end

Given('The KYC is verified') do
  @investor_kyc ||= InvestorKyc.last
  @investor_kyc.update_columns(verified: true, submission_status: "verified", completed_by_investor: true)
end

When('I navigate to the KYC page') do
  visit(investor_kyc_path(@investor_kyc))
end

When('I send the updates required notification') do
  expect(page).to have_content("Updates Required", wait: 5)
  click_on("Updates Required")
  click_on("Proceed")
  expect(page).to have_content("Notification sent successfully", wait: 5)
end

Then('the updates required notification should be sent') do
  notification_receiver = User.where(entity: @entity).where(first_name: "Testuser").first || User.where(entity: @entity).first
  current_email = nil
  emails_sent_to(notification_receiver.email).each do |email|
    puts "#{email.subject} #{email.to} #{email.cc} #{email.bcc}"
    # notify_updates_requested is shared by both directions; match on the method name in the subject family
    current_email = email if email.subject.downcase.include?("action required") || email.subject.downcase.include?("update requested for kyc")
  end
  puts "No email found for #{notification_receiver.email}" if current_email.nil?
  # This flow is investor→fund: the button passes a hardcoded message as params[:message]
  # which becomes @message in the template (overriding the default text).
  expect(current_email.body).to include "has requested updates"
end
