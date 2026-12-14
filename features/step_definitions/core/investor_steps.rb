# Steps moved from features/step_definitions/shared/investor.rb (2026-12-08): the ones used mostly by features under
# features/core/. Helpers they call stay in features/step_definitions/shared/investor.rb.

Given('I am at the investor page') do
  visit("/investors")
end

When('I create a new investor {string}') do |arg1|
  @investor_entity = FactoryBot.build(:entity, entity_type: "Investor")
  key_values(@investor_entity, arg1)
  click_on("New Stakeholder")

  if Entity.vcs.any?
    fill_in('investor_investor_name', with: @investor_entity.name)
    # No autocomplete pick here: @investor_entity is new (FactoryBot.build), so there is no existing
    # entity to choose. The old `find('ui-menu-item-wrapper', ...) if has_css?` (selector missing its
    # dot) never clicked - it only spent the full default wait for a menu that doesn't appear.
  end
  fill_in('investor_investor_name', with: @investor_entity.name)
  fill_in('investor_primary_email', with: @investor_entity.primary_email)
  select("Founder", from: "investor_category")

  click_on("Save")
end

When('I update the investor {string}') do |args|
  @investor = Investor.last
  key_values(@investor, args)
  @investor.investor_name += " Updated"
  visit(edit_investor_path(@investor))

  fill_in('investor_investor_name', with: @investor.investor_name)
  select("Founder", from: "investor_category")
  fill_in('investor_tag_list', with: @investor.tag_list)
  # fill_in('investor_primary_email', with: @investor_entity.primary_email)

  click_on("Save")
end

Then('an investor should be created') do
  @investor = Investor.last
  expect(@investor.investor_name.include?(@investor_entity.name)).to eq(true)
  expect(@investor.category).to eq("Founder")
end

Then('an investor entity should be created') do
  puts @investor.to_json
  @investor_entity = Entity.find_by(name: @investor.investor_name)
  expect(@investor.investor_name.include?(@investor_entity.name)).to eq(true)
  expect(@investor.investor_entity_id).to eq(@investor_entity.id)
  expect(@investor.entity_id).to eq(@user.entity_id)
  expect(@investor.primary_email).to eq(@investor_entity.primary_email)
end

Then('an investor entity should not be created') do
  expect(Entity.where(name: @investor.investor_name).count).to eq(1)

  expect(@investor_entity.name.include?(@investor_entity.name)).to eq(true)
  expect(@investor.investor_entity_id).to eq(@investor_entity.id)
  expect(@investor.entity_id).to eq(@user.entity_id)
end

Then('I should see the investor details on the details page') do
  visit investor_path(@investor)
  find(".show_details_link").click
  expect(page).to have_content(@investor.investor_name)
  expect(page).to have_content(@investor.category)
  expect(page).to have_content(@investor.primary_email)
  # expect(page).to have_content(@investor.entity.name)
  expect(page).to have_content(@investor.tag_list) if @investor.tag_list.present?
end

Given('there is an existing investor {string}') do |arg1|
  steps %(
        Given there is an existing investor entity "#{arg1}"
    )
  @investor = FactoryBot.build(:investor, investor_entity_id: @investor_entity.id, entity_id: @entity.id)
  # Only apply attrs the Investor model actually has — arg1 is shared with the nested
  # "investor entity" step above, and keys like "entity_type" only apply to the entity.
  investor_attrs = arg1.split(";").select { |kv| @investor.respond_to?("#{kv.split('=').first}=") }.join(";")
  key_values(@investor, investor_attrs) if investor_attrs.present?
  @investor.save!

  puts "\n####Investor####\n"
  puts @investor.to_json
end

Given('there is an existing investor {string} with {string} users and investor_access_tags {string}') do |arg1, count, tags|
  steps %(
    Given there is an existing investor "#{arg1}" with "#{count}" users
  )
  # tag_list is the correct column name on investor_accesses (not tags)
  @investor.investor_accesses.update_all(tag_list: tags)
  @investor_access.reload
end

Given('there is an existing investor entity {string}') do |arg1|
  @investor_entity = FactoryBot.build(:entity, entity_type: "Investor")
  key_values(@investor_entity, arg1)
  @investor_entity.save!
  puts "\n####Investor Entity####\n"
  puts @investor_entity.to_json
  EntityIndex.import
end

When('I create a new investor {string} for the existing investor entity') do |args|
  @new_investor = FactoryBot.build(:investor)
  key_values(@new_investor, args)
  click_on("New Stakeholder")

  fill_in('investor_investor_name', with: @investor_entity.name)
  first('.ui-menu-item-wrapper', text: @investor_entity.name).click if page.has_css?(".ui-menu-item-wrapper")
  fill_in('investor_primary_email', with: @new_investor.primary_email)
  select("Founder", from: "investor_category")

  click_on("Save")
end

Then('the investor accesses must have the data in the sheet') do
  file = File.open('./public/sample_uploads/investor_access.xlsx', "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  investor_accesses = @entity.investor_accesses
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    ia = investor_accesses[idx - 1]
    puts "Checking import of #{ia.investor.investor_name}"
    expect(ia.investor.investor_name).to eq(user_data["Stakeholder"].strip)
    expect(ia.email).to eq(user_data["Email"])
    expect(ia.cc).to eq(user_data["Cc"])
    expect(ia.first_name).to eq(user_data["First Name"])
    expect(ia.last_name).to eq(user_data["Last Name"])
    expect(ia.phone).to eq(user_data["Phone"]&.to_s)
    expect(ia.approved).to eq((user_data["Approved"] == "Yes" ? true : false))
    expect(ia.whatsapp_enabled).to eq((user_data["Whatsapp Enabled"] == "Yes" ? true : false))
    expect(ia.import_upload_id).to eq(ImportUpload.last.id)
  end
end

Then('There should be {string} investor access created') do |count|
  expect(InvestorAccess.count).to eq(count.to_i)
  InvestorAccess.find_each do |ia|
    # Now ia.whatsapp_enabled can be different from user.whatsapp_enabled and both need to be set to send WA
    # ia.whatsapp_enabled.should == ia.user.whatsapp_enabled
    expect(ia.user.whatsapp_enabled).to eq(true)
    puts "Checking import of #{ia.first_name} #{ia.last_name} #{ia.email} #{ia.phone} #{ia.approved} #{ia.whatsapp_enabled}"
    expect(ia.first_name).to eq(ia.user.first_name)
    expect(ia.last_name).to eq(ia.user.last_name)
    expect(ia.phone).to eq(ia.user.phone)
    expect(ia.email).to eq(ia.user.email)
  end
end

Then('There should be {string} investors created') do |count|
  expect(@entity.investors.count).to eq(count.to_i)
end

Then('the investors must have the data in the sheet') do
  puts "Checking import of #{@import_file}"
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  investors = @entity.investors.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    inv = investors[idx - 1]
    puts "Checking import of #{user_data}"
    expect(inv.investor_name).to eq(user_data["Name"].strip)
    expect(inv.tag_list).to eq(user_data["Tags"])
    expect(inv.category).to eq(user_data["Category"])
    expect(inv.sector).to eq(user_data["Sector"])
    expect(inv.city).to eq(user_data["City"])
    expect(inv.primary_email).to eq(user_data["Primary Email"])
    expect(inv.import_upload_id).to eq(ImportUpload.last.id)
  end
end

Then('the investors must be added to the fund') do
  @fund.reload
  # puts @fund.investors.to_json
  investors = @entity.investors.to_set
  fund_investors = @fund.investors.to_set
  expect(investors.length).to eq(fund_investors.length)

  expect(investors).to eq(fund_investors)
end

Given('I create a new InvestorKyc {string} with files {string} for {string}') do |args, files, kyc_url_params|
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
  files = files.downcase
  key_values(@investor_kyc, args)
  # InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user: false)
  puts "\n########### KYC ############"
  puts @investor_kyc.to_json

  class_name = @investor_kyc.type_from_kyc_type.underscore

  if kyc_url_params.present?
    # For Investors create thier own KYC
    visit(new_investor_kyc_path(eval(kyc_url_params)))
  else
    # For Funds creating KYCs
    visit(investor_kycs_path)
    click_on("New KYC")
    click_on("Individual")
    # sleep(2)
    select(@investor_kyc.investor.investor_name, from: "#{class_name}_investor_id")
  end

  if files.include?("pan")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_upload_pan_tax_id' do
        click_on 'Choose file'
      end
    end
    # Was sleep(4) after the if: wait for this field's direct upload to land (upload_helpers.rb).
    # No-raise, like the sleep - the form's own required-file check still catches a missing file.
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_pan_tax_id', raise_on_timeout: false)
  end

  fill_in("#{class_name}_full_name", with: @investor_kyc.full_name)
  fill_in("#{class_name}_PAN", with: @investor_kyc.PAN)
  fill_in("#{class_name}_birth_date", with: @investor_kyc.birth_date)
  click_on("Next")
  # sleep(3)

  if files.include?("address proof")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_upload_address_proof' do
        click_on 'Choose file'
      end
    end
    # Was the sleep(2) below the commented block: scoped, because PAN took the same file
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_address_proof', raise_on_timeout: false)
  end
  # if files.include?("cancelled cheque")
  #   binding.pry
  #   page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
  #     within '#custom_file_upload_cancelled_cheque_bank_statement' do
  #       click_on 'Choose file'
  #     end
  #   end
  # end

  fill_in("#{class_name}_address", with: @investor_kyc.address)
  fill_in("#{class_name}_corr_address", with: @investor_kyc.corr_address)
  fill_in("#{class_name}_bank_name", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_branch", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_account_number", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_ifsc_code", with: @investor_kyc.ifsc_code)
  # D23: Account Type now has include_blank so it must be explicitly selected
  select("Savings Account", from: "#{class_name}_bank_account_type")
  click_on("Next")
  # sleep(1)

  if kyc_url_params.blank?
    fill_in("#{class_name}_expiry_date", with: @investor_kyc.expiry_date)
    fill_in("#{class_name}_comments", with: @investor_kyc.comments)
  end

  if files.include?("f1")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_f1' do
        click_on 'Choose file'
      end
    end
    # Was one sleep(2) after both ifs: wait for each field's own upload instead
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_f1', raise_on_timeout: false)
  end

  if files.include?("f2")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_f2' do
        click_on 'Choose file'
      end
    end
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_f2', raise_on_timeout: false)
  end

  if args.include?("properties")
    @investor_kyc.properties.each do |key, value|
      name = FormCustomField.to_name(key)
      fill_in("#{class_name}_properties_#{name}", with: value)
    end
  end

  click_on("Save")
  # sleep(1)
  expect(page).to have_content("successfully")
end

Then('I should see the kyc documents {string}') do |docs|
  @investor_kyc = InvestorKyc.last
  document_names = @investor_kyc.documents.pluck(:name)
  docs.split(",").each do |doc_name|
    puts "Checking for #{doc_name}"
    expect(document_names.include?(doc_name)).to eq(true)
  end
end

# Confirms a partial/draft save did NOT persist a document for the given custom field —
# i.e. the missing required file genuinely was left blank, not silently attached.
Then('I should not see the kyc document {string}') do |custom_field_name|
  @investor_kyc = InvestorKyc.last
  document_names = @investor_kyc.documents.pluck(:name)
  expect(document_names.include?(custom_field_name)).to eq(false)
end

# Reopens an already-saved KYC and attaches a file to a required custom File field that
# was left blank on a previous (partial) save, then saves again to complete it.
When('I edit the investor kyc and upload the missing custom file {string}') do |custom_field_name|
  @investor_kyc = InvestorKyc.last
  field_id = FormCustomField.to_name(custom_field_name)

  # No sleeps between these: visit and every click wait for the Stimulus controllers to connect
  # (features/support/stimulus_ready.rb), and the wizard switches panels with an instant
  # jQuery hide/show, so click_on("Next") always finds the current panel's button
  visit(edit_investor_kyc_path(@investor_kyc))
  click_on("Next")
  click_on("Next")

  page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
    within "#custom_file_#{field_id}" do
      click_on 'Choose file'
    end
  end
  # Was sleep(2): wait for this field's upload (no-raise, like the sleep)
  wait_for_upload('Offer_1_SPA.pdf', within: "#custom_file_#{field_id}", raise_on_timeout: false)

  click_on("Save")
  expect(page).to have_content("successfully")
end

Then('I can send KYC reminder to approved users') do
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @investor.entity, investor: @investor, verified: false)
  InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user: false)
  @investor_kyc.entity
  investor = @investor_kyc.investor
  @users = FactoryBot.create_list(:user, 2, entity: @investor.investor_entity)
  @users.each do |user|
    InvestorAccess.create!(investor: investor, user: user,
                           entity_id: investor.entity_id,
                           first_name: user.first_name,
                           last_name: user.last_name,
                           email: user.email, approved: true)
  end
  @last_user = @users.last
  @last_user.update(whatsapp_enabled: true, phone: "1234567890", call_code: "91")
  @last_user.entity.entity_setting.update(sandbox_numbers: "917721046692", sandbox: true)
  investor.entity.permissions.set(:enable_whatsapp)
  investor.entity.save!
  visit(investor_kycs_path)
  # sleep(2)
  # The index toolbar button opens the sendKycRemindersModal (a Bootstrap confirmation
  # modal); its footer submit is "Send Reminders" - it replaced the old confirm#popup
  # "Proceed" button when the modal was introduced.
  click_on("Send KYC Reminders")
  click_on("Send Reminders")
  # sleep(2)
  expect(page).to have_content("KYC Reminder sent successfully")
end

Then('Notifications are created for KYC Reminders') do
  expect(Noticed::Notification.where(recipient_id: @users.pluck(:id)).count).to eq(2)
  expect(Noticed::Notification.where(recipient_id: @users.pluck(:id)).pluck(:type).uniq.count).to eq(1)
  expect(Noticed::Notification.where(recipient_id: @users.pluck(:id)).pluck(:type).uniq.last).to eq("InvestorKycNotifier::Notification")
end

Then('I cannot send KYC reminder as no approved users are present') do
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @investor.entity, investor: @investor, verified: false)
  InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user: false)
  @investor_kyc.entity
  investor = @investor_kyc.investor
  @users = FactoryBot.create_list(:user, 2, entity: @investor.investor_entity)
  @users.each do |user|
    InvestorAccess.create!(investor: investor, user: user,
                           entity_id: investor.entity_id,
                           first_name: user.first_name,
                           last_name: user.last_name,
                           email: user.email, approved: false)
  end
  visit(investor_kyc_path(@investor_kyc))
  # sleep(2)
  click_on("KYC Actions")
  click_on("Send KYC Reminder")
  # sleep(1)
  click_on("Proceed")
  # sleep(2)
  expect(page).to have_content("KYC Reminder could not be sent as no user has been assigned to the investor")
end

Then('I should see the investor kyc details on the details page') do
  expect(page).to have_content(@investor_kyc.entity.name)
  expect(page).to have_content(@investor_kyc.kyc_type.titleize)
  # The stakeholder is the fund's own record of the investor: fund users see it, investors must not
  if @user.reload.curr_role_investor?
    expect(page).to have_no_content(@investor_kyc.investor.investor_name)
  else
    expect(page).to have_content(@investor_kyc.investor.investor_name)
  end
  expect(page).to have_content(@investor_kyc.PAN)
  expect(page).to have_content(@investor_kyc.full_name)
  expect(page).to have_content(I18n.l(@investor_kyc.birth_date, format: :day_month_year)) if @investor_kyc.birth_date
  expect(page).to have_content(@investor_kyc.address)
  expect(page).to have_content(@investor_kyc.corr_address)
  expect(page).to have_content(@investor_kyc.bank_account_number)
  expect(page).to have_content(@investor_kyc.ifsc_code)
end

Given('a InvestorKyc is created with details {string} by {string}') do |args, investor_user|
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor)
  key_values(@investor_kyc, args)
  investor_user = investor_user == "true"
  expect(InvestorKycCreate.wtf?(investor_kyc: @investor_kyc, investor_user:).success?).to eq(true)
end

Given('there is a custom notification {string} in place for the KYC') do |args|
  @custom_notification = CustomNotification.build(entity: @entity, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), for_type: "InvestorKyc", owner: @entity)
  key_values(@custom_notification, args)
  @custom_notification.save!
end

Given('there is a custom notification with placeholders for the KYC with subject {string} and email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(
    entity: @entity,
    for_type: "InvestorKyc",
    owner: @entity,
    email_method: email_method,
    subject: subject,
    body: "Dear {{user_full_name}}, KYC for {{investor_name}} of {{fund_name}}. Unknown: {{not_a_real_placeholder}}.",
    whatsapp: "Placeholder test",
    enabled: true
  )
end

Then('the KYC notification placeholders are resolved correctly for {string}') do |_email_method|
  @custom_notification.should_not be_nil

  user = InvestorAccess.includes(:user).first.user
  open_email(user.email)
  expect(current_email).not_to be_nil
  body = current_email.body.to_s

  # Known InvestorKycMailer placeholders resolved
  expect(body).not_to include("{{user_full_name}}")
  expect(body).not_to include("{{investor_name}}")
  expect(body).not_to include("{{fund_name}}")
  expect(body).to include(@investor_kyc.full_name)

  # entity.name resolves from entity_name base placeholder
  expect(body).to include(@entity.name)

  # Unknown placeholder preserved
  expect(body).to include("{{not_a_real_placeholder}}")

  clear_emails
end

Then('the first notification has latest {string} and enable {string}') do |latest, enabled|
  expect(CustomNotification.first.latest.to_s).to eq(latest)
  expect(CustomNotification.first.enabled.to_s).to eq(enabled)
end

Then('the second notification has latest {string} and enable {string}') do |latest, enabled|
  expect(CustomNotification.last.latest.to_s).to eq(latest)
  expect(CustomNotification.last.enabled.to_s).to eq(enabled)
end

Given('notification should be sent {string} to the investor for {string}') do |sent, cn_args|
  cn = CustomNotification.new
  key_values(cn, cn_args)
  user = InvestorAccess.includes(:user).first.user
  open_email(user.email)
  puts "Checking email for #{user.email} with email_method: #{cn.email_method}, subject: #{current_email&.subject}"
  if sent == "true"
    expect(current_email.subject).to include @entity.custom_notification(cn.email_method).subject
    clear_emails
  else
    current_email.should be_nil
  end
end

Given('notification should be sent {string} to the user for {string}') do |sent, cn_args|
  cn = CustomNotification.new
  key_values(cn, cn_args)
  user = @entity.employees.first
  open_email(user.email)
  puts "Checking email for #{user.email} with email_method: #{cn.email_method}, subject: #{current_email&.subject}"
  if sent == "true"
    expect(current_email.subject).to include @entity.custom_notification(cn.email_method).subject
    clear_emails
  else
    current_email.should be_nil
  end
end

Given('the kyc reminder is sent to the investor') do
  @entity.reload.investor_kycs.each do |kyc|
    kyc.send_kyc_form(reminder: true)
  end
end

Given('the investor has investor notice entry') do
  @investor ||= Investor.last
  @notice = InvestorNotice.create!(entity_id: @entity.id, owner: Deal.last, start_date: Time.zone.today, end_date: Time.zone.today + 1.month, active: true, title: "Test 1")
  @notice_entry = InvestorNoticeEntry.create!(investor_id: @investor.id, investor_notice_id: @notice.id,
                                              investor_entity_id: @investor.investor_entity_id,
                                              entity_id: @investor.entity_id, active: true)
end

Given('I update the investors investor entity id') do
  @investor.update(investor_entity_id: Entity.last.id)
end

Then('investor entity id should be updated in expected objects') do
  @investor.reload
  expect(@deal_investor.reload.investor_entity_id).to(eq(@investor.investor_entity_id))
  expect(@notice_entry.reload.investor_entity_id).to(eq(@investor.investor_entity_id))
  expect(InvestorAccess.last.investor_entity_id).to(eq(@investor.investor_entity_id))
end

When('I go to the Investor Kycs index page') do
  visit(investor_kycs_path)
end

When('I filter the investors with {string}') do |string|
  @investor_kyc = InvestorKyc.find_by(full_name: string)
  InvestorKycIndex.import!
  # Was sleep(1), waiting out Elasticsearch's ~1 s refresh so the import is searchable; ask ES to
  # refresh the index now instead
  Chewy.client.indices.refresh(index: InvestorKycIndex.index_name)
  fill_in("search_input", with: string)
  # No sleep(0.5): Enter submits at once (search_controller.js), and the debounced input search
  # that fires 900 ms later sees an unchanged value and does nothing
  # press enter key
  find("#search_input").send_keys(:return)
end

When('I update the investor email to {string}') do |new_email|
  @investor ||= Investor.last
  visit(edit_investor_path(@investor, primary_email_edit: true))

  fill_in('investor_primary_email', with: new_email)
  click_on("Save")
end

Given('an entity exists with email {string}') do |email|
  @existing_entity = FactoryBot.create(:entity, primary_email: email, entity_type: "Investor")
end

Then('the investor should now be linked to the entity with email {string}') do |email|
  @investor = Investor.last
  linked_entity = @investor.investor_entity
  expect(linked_entity.primary_email).to eq(email)
end

Then('a new entity should have been created with email {string}') do |email|
  expect(Entity.where(primary_email: email).count).to eq(1)
end

Then('the investor entity should still be the same') do
  @investor.reload
  expect(@investor.investor_entity_id).to eq(@original_investor_entity_id)
end

Then('I remember the current investor entity') do
  @investor ||= Investor.last
  @original_investor_entity_id = @investor.investor_entity_id
end

Given('the investor has an investor access for user {string}') do |email|
  @investor = Investor.last
  @test_user = FactoryBot.create(:user, email: email, entity_id: @investor.investor_entity_id)
  FactoryBot.create(:investor_access,
                    investor: @investor,
                    entity: @entity,
                    user: @test_user,
                    email: email,
                    approved: true)
end

Then('the investor primary email should still be {string}') do |email|
  # Reload from DB — the blocked update must not have persisted the new email
  expect(@investor.reload.primary_email).to eq(email)
end

Then('no entity should exist with email {string}') do |email|
  # The users-exist guard bails out of reassign_entity_on_email_change before
  # the entity lookup, so a blocked save must not leave an orphan Entity behind
  expect(Entity.where(primary_email: email)).not_to exist
end

When('I visit the edit page for the investor') do
  @investor ||= Investor.last
  visit(edit_investor_path(@investor))
end

Then('I should not see the Edit Email button') do
  expect(page).not_to have_selector("#editEmailBtn")
end

Then('I should see the filtered investors with {string}') do |string|
  expect(page).to have_content(string)
  expect(page).to have_content(@investor_kyc.investor_name)
  expect(page).to have_content(@investor_kyc.kyc_type.titleize)
  InvestorKyc.where.not(full_name: string).find_each do |kyc|
    expect(page).not_to have_content(kyc.investor_name)
  end
end

Given('there is another entity {string}') do |args|
  @entity_2 = FactoryBot.build(:entity)
  key_values(@entity_2, args)
  @entity_2.save!
  puts "\n####Entity 2####\n"
  puts @entity_2.to_json
  puts "Entity Permissions: #{@entity_2.permissions}"
end

Given('There are account entries with parent as investors') do
  expect(@entity.investors.count).to be > 0
  idx = 1
  @entity.investors.find_each do |investor|
    AccountEntry.create!(
      parent_type: "Investor",
      parent_id: investor.id,
      fund:               @fund,
      entity:             @entity,
      name:               "Entry #{idx}",
      entry_type:         "EXPENSE",
      reporting_date:     Time.zone.now,
      amount_cents:       rand(1..100_000_000),
      capital_commitment: nil
    )
    idx += 1
  end
end

Given('There are Account Entries in another entity with parent as investors') do
  expect(@entity.investors.count).to be > 0
  idx = 1
  @entity.investors.find_each do |investor|
    AccountEntry.create!(
      parent_type: "Investor",
      parent_id: investor.id,
      fund:               @fund,
      entity:             @entity_2,
      name:               "Entry #{idx}",
      entry_type:         "EXPENSE",
      reporting_date:     Time.zone.now,
      amount_cents:       rand(1..100_000_000),
      capital_commitment: nil
    )
    idx += 1
  end
end

When('I update the Investor names') do
  @og_names = {}
  @entity.investors.find_each do |inv|
    @og_names[inv.id] = inv.to_s[0..254]
    inv.investor_name = "Updated #{inv.investor_name}"
    inv.save validate: false
    expect(inv.investor_name).not_to eq(@og_names[inv.id])
  end
end

Then('The account entries must have updated parent name') do
  puts "AE PARENT NAME                INVESTOR NAME"
  @entity.investors.find_each do |investor|
    AccountEntry.where(parent_type: "Investor", parent_id: investor.id, entity: @entity).find_each do |entry|
      puts "#{entry.parent_name} ||| #{investor.to_s[0..254]}"
      expect(entry.parent_name).to eq(investor.to_s[0..254])
    end
  end
end

Then('The account entries in another entity must not have updated parent name') do
  puts "AE PARENT NAME                INVESTOR NAME"
  @entity.investors.find_each do |investor|
    AccountEntry.where(parent_type: "Investor", parent_id: investor.id, entity: @entity_2).find_each do |entry|
      puts "#{entry.parent_name} ||| #{investor.to_s[0..254]}"
      expect(entry.parent_name).not_to eq(investor.to_s[0..254])
      expect(entry.parent_name).to eq(@og_names[entry.parent_id])
    end
  end
end
