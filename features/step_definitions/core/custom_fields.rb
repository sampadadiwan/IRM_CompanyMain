
Given('I go to add a new custom form') do
  visit(new_form_type_path(debug: true))
  # click_link("New Form Type")
end

Given('I add a custom form for {string} with reg env {string} and tag {string}') do |class_name, reg_env, tag|
  # Rename existing form types to avoid uniqueness conflict
  if FormType::MULTIPLE_FORM_TYPES_ALLOWED.exclude?(class_name)
    FormType.where(name: class_name).update_all(name: "#{class_name}_#{SecureRandom.hex(4)}")
  end
  select(class_name, from: "form_type_name")
  fill_in("form_type_tag", with: tag)
  fill_in("form_type_reg_env", with: reg_env)
  click_on("Save")
  # Was sleep(2) before reading FormType.last: wait for the create's redirect flash instead. Capped
  # and non-failing like the sleep - on a refused save (form re-rendered) it just moves on
  page.has_content?("Form type was successfully created.", wait: 10)
  @form_type = FormType.last
end

Then('{string} regulatory fields are added to the {string} form') do |reg_env, class_name|
  @form_type ||= FormType.where(name: class_name).last
  if reg_env.present?
    # Check if the regulatory fields are present
    expect(@form_type.form_custom_fields.where(reg_env: reg_env).count).to be > 0
  else
    # Check if no regulatory fields are present
    # verify that there are no form custom fields with a non-nil reg_env i.e. they are all nil
    expect(@form_type.form_custom_fields.where.not(reg_env: nil).count).to eq(0)
  end
end

Given('I add a new {string} KYC with custom form tag {string}') do |type, tag|
  click_on("New KYC")
  type = type.gsub("Kyc", "")
  puts "Adding new #{type} KYC with tag #{tag}"
  puts "Entity form types #{@entity.form_types.pluck(:name, :tag).inspect}"
  if tag.present? && @entity.form_types.where(name:"IndividualKyc").count > 1
    # all("#{type} (#{tag})").first.click
    click_on("#{type} (#{tag})")
    # Clicks the second link/button
    # puts all(:link_or_button, "#{type} (#{tag})")[1]
    # all(:link_or_button, "#{type} (#{tag})")[1].click
  else
    # all("#{type}").first.click
    all(:link_or_button, "#{type}")[2].click
    # click_on("#{type}")
  end
end

Given('I fill InvestorKyc details with regulatory fields {string} with files {string} for {string}') do |args, files, kyc_url_params|
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
  files = files.downcase
  key_values(@investor_kyc, args)

  puts "\n########### KYC ############"
  puts @investor_kyc.to_json

  # class_name = @investor_kyc.type_from_kyc_type.underscore
  class_name = "individual_kyc"

  if !current_path.include?("edit")
    select(@investor_kyc.investor.investor_name, from: "#{class_name}_investor_id")
  end

  if files.include?("pan")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_upload_pan_tax_id' do
        click_on 'Choose file'
      end
    end
    # Was sleep(4): wait for this field's direct upload (upload_helpers.rb). No-raise, like the
    # sleep - the form's own required-file check still catches a missing file
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_pan_tax_id', raise_on_timeout: false)
  end

  fill_in("#{class_name}_full_name", with: @investor_kyc.full_name)
  fill_in("#{class_name}_PAN", with: @investor_kyc.PAN)
  fill_in("#{class_name}_birth_date", with: @investor_kyc.birth_date)
  click_on("Next")
  #sleep(3)


  if files.include?("address proof")
    page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
      within '#custom_file_upload_address_proof' do
        click_on 'Choose file'
      end
    end
    # Was a sleep(2) after the if: scoped, because PAN took the same file
    wait_for_upload('Offer_1_SPA.pdf', within: '#custom_file_upload_address_proof', raise_on_timeout: false)
  end

  fill_in("#{class_name}_address", with: @investor_kyc.address)
  fill_in("#{class_name}_corr_address", with: @investor_kyc.corr_address)
  fill_in("#{class_name}_bank_name", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_branch", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_account_number", with: @investor_kyc.bank_account_number)
  # A required detail: without it the KYC cannot be verified (D-K), which regulatory_custom_fields.feature does next
  select("Savings Account", from: "#{class_name}_bank_account_type")
  fill_in("#{class_name}_ifsc_code", with: @investor_kyc.ifsc_code)
  click_on("Next")
  #sleep(1)

  # go to regulatory custom fields page
  if args.include?("properties")
    click_on("Next")
    @investor_kyc.properties.each do |key, value|
      name = FormCustomField.to_name(key)
      select(value, from: "#{class_name}_properties_#{name}")
    end
  end
  #sleep(1)
  click_on("Save")

  expect(page).to have_content("successfully")

end

Given('I go to KYCs page') do
  visit(investor_kycs_path)
end

Given('I edit the {string} kyc') do |position|
  @kyc = if position == "first"
           InvestorKyc.first
         else
           InvestorKyc.last
         end
  visit(edit_investor_kyc_path(@kyc))
end

Given('I fill in all details and regulatory custom fields are not present in the form') do
  # three steps
end

Given('I go to PortfolioCompany show page') do
  @portfolio_company ||= PortfolioCompany.first
  visit(investor_path(@portfolio_company))
end

Given('I go to the Instruments tab') do
  open_tab_pane("instruments-tab") # under the portfolio company page's Instruments dropdown
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  # No sleep(1): the next step's click_on("New") waits for the pane's button itself
end

Given('I add a new Instrument with custom form tag {string}') do |tag|
  # Scoped to the pane: the sidebar has its own "New" links
  within("#instruments-tab") { click_on("New") }
  if tag.present? && @portfolio_company.entity.form_types.where(name:"InvestmentInstrument").count > 1
  click_on("Investment Instrument (#{tag})")
  else
    click_on("Investment Instrument")
  end
end

Given('I fill the instrument form with the regulatory fields') do
  fill_in("investment_instrument_name", with: "Test Instrument")
  select("INR", from: "investment_instrument_currency")
  fill_in("investment_instrument_investment_domicile", with: "Domestic")
  select("Mutual Fund (MF)", from: "investment_instrument_properties_sebi_type_of_investee_company")
  select("Unlisted Equity/Equity Linked", from: "investment_instrument_properties_sebi_type_of_security")
  fill_in("investment_instrument_properties_sebi_details_of_security", with: "Test Security Details")
  fill_in("investment_instrument_properties_sebi_isin", with: "INE123456789")
  fill_in("investment_instrument_properties_sebi_registration_number", with: "SEBI123456")
  select("Yes", from: "investment_instrument_properties_sebi_is_associate")
  select("Yes", from: "investment_instrument_properties_sebi_is_managed_or_sponsored_by_aif")
  select("Biotechnology", from: "investment_instrument_properties_sebi_sector")
  select("Yes", from: "investment_instrument_properties_sebi_offshore_investment")
  click_on("Save")
  @instrument = InvestmentInstrument.last
end

Then('I should see the Instrument details on the details page and regulatory fields {string}') do |fields_present|
  @instrument = InvestmentInstrument.last
  visit(investment_instrument_path(@instrument))
  expect(page).to have_content("Test Instrument")
  expect(page).to have_content("INR")
  expect(page).to have_content("Domestic")
  if fields_present == "present"
    expect(page).to have_css('a.show_details_link[href=".show_reporting_fields"]', visible: true)
    find('a.show_details_link[href=".show_reporting_fields"]', visible: true).click

    expect(page).to have_content("Reporting Fields")
    expect(page).to have_content("Type of Investee Company")
    expect(page).to have_content("Type of Security")
    expect(page).to have_content("Details of Security (if Type of Security chosen is Others)")
    expect(page).to have_content("ISIN")
    expect(page).to have_content("SEBI Registration Number")
    expect(page).to have_content("Is Associate")
    expect(page).to have_content("Is Managed or Sponsored by AIF")
    expect(page).to have_content("Sector")
    expect(page).to have_content("Offshore Investment")

    expect(page).to have_content("Mutual Fund (MF)")
    expect(page).to have_content("Unlisted Equity/Equity Linked")
    expect(page).to have_content("Test Security Details")
    expect(page).to have_content("INE123456789")
    expect(page).to have_content("SEBI123456")
    expect(page).to have_content("Yes")
    expect(page).to have_content("Biotechnology")
  else
    expect(page).not_to have_content("Type of Investee Company")
    expect(page).not_to have_content("Type of Security")
    expect(page).not_to have_content("Details of Security (if Type of Security chosen is Others)")
    # No "ISIN" check here: the instrument's own market-data ISIN row (show.html.erb) is
    # always rendered, so the label is on the page whether or not the SEBI field exists.
    expect(page).not_to have_content("SEBI Registration Number")
    expect(page).not_to have_content("Is Associate")
    expect(page).not_to have_content("Is Managed Or Sponsored by AIF")
    expect(page).not_to have_content("Sector")
    expect(page).not_to have_content("Offshore Investment")
  end
end

Then('I should see the investor kyc details on the details page and regulatory fields {string}') do |string|
  @kyc = InvestorKyc.last
  visit(investor_kyc_path(@kyc))
  expect(page).to have_content(@kyc.full_name)
  expect(page).to have_content(@kyc.PAN)
  expect(page).to have_content(I18n.l(@kyc.birth_date, format: :day_month_year))
  expect(page).to have_content(@kyc.address)
  expect(page).to have_content(@kyc.corr_address)
  expect(page).to have_content(@kyc.bank_account_number)
  expect(page).to have_content(@kyc.ifsc_code)
  if string == "present"
    # expect(page).to have_css('a.show_details_link[href=".show_reporting_fields_SEBI"]', visible: true)
    # find('a.show_details_link[href=".show_reporting_fields_SEBI"]', visible: true).click
    expect(page).to have_content("Reporting Fields")
    expect(page).to have_content("Investor Category")
    expect(page).to have_content("Investor Sub Category")
    expect(page).to have_content(@kyc.json_fields["sebi_investor_category"])
    expect(page).to have_content(@kyc.json_fields["sebi_investor_sub_category"])
  else
    expect(page).not_to have_css('a.show_details_link[href=".show_reporting_fields_SEBI"]')
    expect(page).not_to have_content("Investor Category")
    expect(page).not_to have_content("Investor Sub Category")
  end
end


Given('I fill the instrument form without the regulatory fields') do
  fill_in("investment_instrument_name", with: "Test Instrument 2")
  select("INR", from: "investment_instrument_currency")
  fill_in("investment_instrument_investment_domicile", with: "Domestic")
  click_on("Save")
  # Was sleep(2) before reading InvestmentInstrument.last: wait for the create's flash instead
  # (capped and non-failing like the sleep)
  page.has_content?("Investment instrument was successfully created.", wait: 10)
  @instrument = InvestmentInstrument.last
end



Then('{string} regulatory fields are not added to the {string} form') do |reg_env, class_name|
  @form_type ||= FormType.where(name: class_name).last
  expect(@form_type.form_custom_fields.where(reg_env: reg_env).count).to eq(0)
end

Given('I go and edit the {string} custom form with tag {string} and url param {string}') do |class_name, tag, url_param|
  temp_path = edit_form_type_path(@form_type)
  if url_param.present?
    temp_path += "?#{url_param}"
  end
  visit temp_path
end

Given('I fill in the reg env with {string} and save') do |reg_env|
  fill_in("form_type_reg_env", with: reg_env)
  click_on("Save")
  # Was sleep(2) before the reload: wait for the update's flash (capped and non-failing like the sleep)
  page.has_content?("Form type was successfully updated.", wait: 10)
  @form_type.reload
end

Given('I am using the last instrument created with the custom form tag {string}') do |tag|
  temp_form_type = FormType.where(name: "InvestmentInstrument", tag: tag).last
  expect(temp_form_type).not_to be_nil, "Form Type with name InvestmentInstrument and tag #{tag} not found"
  expect(@form_type).to eq(temp_form_type), "Expected form type to be #{temp_form_type.name} but was #{@form_type.name}"
  @instrument = InvestmentInstrument.where(form_type_id: @form_type.id).last
end

Given('I go to see the Instrument details on the details page') do
  visit(investment_instrument_path(@instrument))
  expect(page).to have_content(@instrument.name)
end

Given('I go to edit the instrument created with the custom form tag {string}') do |tag|
  temp_form_type = FormType.where(name: "InvestmentInstrument", tag: tag).last
  expect(temp_form_type).not_to be_nil, "Form Type with name InvestmentInstrument and tag #{tag} not found"
  expect(@form_type).to eq(temp_form_type), "Expected form type to be #{temp_form_type.name} but was #{@form_type.name}"

  @instrument = InvestmentInstrument.where(form_type_id: @form_type.id).last
  visit(edit_investment_instrument_path(@instrument))
end

Given('I edit the instrument form with the regulatory fields') do
  fill_in("investment_instrument_name", with: "Test Instrument")
  fill_in("investment_instrument_investment_domicile", with: "Domestic")
  select("Mutual Fund (MF)", from: "investment_instrument_properties_sebi_type_of_investee_company")
  select("Unlisted Equity/Equity Linked", from: "investment_instrument_properties_sebi_type_of_security")
  fill_in("investment_instrument_properties_sebi_details_of_security", with: "Test Security Details")
  fill_in("investment_instrument_properties_sebi_isin", with: "INE123456789")
  fill_in("investment_instrument_properties_sebi_registration_number", with: "SEBI123456")
  select("Yes", from: "investment_instrument_properties_sebi_is_associate")
  select("Yes", from: "investment_instrument_properties_sebi_is_managed_or_sponsored_by_aif")
  select("Biotechnology", from: "investment_instrument_properties_sebi_sector")
  select("Yes", from: "investment_instrument_properties_sebi_offshore_investment")
  click_on("Save")
  @instrument = InvestmentInstrument.last
end

Given('I add a custom form for {string} with tag {string}') do |class_name, tag|
  select(class_name, from: "form_type_name")
  fill_in("form_type_tag", with: tag)
  click_on("Save")
  # Was sleep(2) before reading FormType.last: wait for the create's redirect flash instead. Capped
  # and non-failing like the sleep - on a refused save (form re-rendered) it just moves on
  page.has_content?("Form type was successfully created.", wait: 10)
  @form_type = FormType.last
end

Given('I go the the form types index page') do
  visit(form_types_path)
end

Given('I click add {string} reporting fields to {string} form from the dropdown') do |reg_env, form_name|
  @form_type ||= FormType.where(name: form_name).last
  within("#form_type_#{@form_type.id}") do
    click_on("Add Reporting Fields")
    within(".dropdown-menu") do
      click_on(reg_env)
    end
  end
  click_on("Proceed")
  # No sleep(1): the expectation below waits for the flash
  expect(page).to have_content("Reporting fields added successfully to #{@form_type.name} #{@form_type.tag.presence || @form_type.id}")
end

Given('I verify the KYC') do
  click_on("Verify")
end

Given('I edit the reporting fields for the verified KYC') do
  expect(page).to have_content("Edit", wait: 5)
  click_on("Edit")
end

Given('I fill in the regulatory fields with {string}') do |properties|
  @kyc ||= InvestorKyc.last
  expect(page).to have_content("#{@kyc.to_s} Reporting Fields")
  properties.split(",").each do |property|
    field_key, value = property.split(":")
    field_key = field_key.strip
    value = value.strip
    puts "Filling in #{field_key} with value #{value}"
    field = "#{@kyc.type.underscore}_properties_#{field_key}"
    select(value, from: field)
  end
  click_on("Save")
  expect(page).to have_content("successfully")
  @kyc.reload
end

Given('I try to edit the reporting via URL') do
  visit(edit_reporting_fields_investor_kyc_path(@kyc))
end

Given('The Kyc is unverified') do
  @kyc.assign_attributes(verified: false, submission_status: "not_sent", completed_by_investor: false)
  @kyc.save(validate: false)
  expect(@kyc.verified).to be_falsey
end

When('I try to save a new InvestorKyc {string} without any files') do |args|
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
  key_values(@investor_kyc, args)

  class_name = @investor_kyc.type_from_kyc_type.underscore

  visit(investor_kycs_path)
  click_on("New KYC")
  click_on("Individual")
  select(@investor_kyc.investor.investor_name, from: "#{class_name}_investor_id")

  fill_in("#{class_name}_full_name", with: @investor_kyc.full_name)
  fill_in("#{class_name}_PAN", with: @investor_kyc.PAN)
  fill_in("#{class_name}_birth_date", with: @investor_kyc.birth_date)
  click_on("Next")
  # No sleep(2): the wizard shows the next step with an instant jQuery show(), and fill_in waits
  # for the field anyway

  fill_in("#{class_name}_address", with: @investor_kyc.address)
  fill_in("#{class_name}_corr_address", with: @investor_kyc.corr_address)
  fill_in("#{class_name}_bank_name", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_branch", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_bank_account_number", with: @investor_kyc.bank_account_number)
  fill_in("#{class_name}_ifsc_code", with: @investor_kyc.ifsc_code)
  # Step 2 always has Next; custom file fields live on Step 3
  click_on("Next")
  # No sleep(1): instant panel switch; click_on waits for the visible Save
  click_on("Save")
end

# Regression coverage for InvestorKycCreate#check_required_file_custom_fields: a fund
# employee's "save partial, complete later" workflow must work even when EVERY mandatory
# field is left blank, not just File custom fields. Skips all fill_in calls and clicks
# straight through the wizard to Save.
When('I try to save a new InvestorKyc as a fund employee with no mandatory fields filled in') do
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity)
  class_name = @investor_kyc.type_from_kyc_type.underscore

  visit(investor_kycs_path)
  click_on("New KYC")
  click_on("Individual")
  select(@investor_kyc.investor.investor_name, from: "#{class_name}_investor_id")
  # No sleeps between these: the wizard switches panels with an instant jQuery hide/show, and
  # click_on finds the current panel's visible button
  click_on("Next")
  click_on("Next")
  click_on("Save")
end

Then('the saved investor kyc should have no mandatory fields filled in') do
  @investor_kyc = InvestorKyc.last
  # full_name is excluded: InvestorKycsController#new auto-fills it from the selected
  # investor's name (investor_kycs_controller.rb:111) regardless of role, so it is never
  # blank even when nothing else was typed into the form.
  %i[PAN birth_date address bank_name bank_branch bank_account_number ifsc_code].each do |field|
    @investor_kyc.public_send(field).should be_blank
  end
end

When('I try to create a custom field {string} for {string} without options') do |args, form_class|
  ft = @entity.form_types.where(name: form_class, tag: "Default").first_or_initialize
  cf = ft.form_custom_fields.build
  key_values(cf, args)
  @cf_save_result = cf.save
  @cf_errors = cf.errors
end

Then('the custom field should not be saved with error {string}') do |msg|
  expect(@cf_save_result).to eq(false)
  @cf_errors.full_messages.join(" ").should include(msg)
end

# Builds one custom field and keeps it on @cf so the assertions below can inspect it.
# Distinct from "the entity has custom fields", which creates several and keeps none.
When('I create a custom field {string} for {string}') do |args, form_class|
  ft = @entity.form_types.where(name: form_class, tag: "Default").first_or_initialize
  ft.save!
  @form_type = ft
  @cf = ft.form_custom_fields.build
  key_values(@cf, args)
  @cf.save!
end

# Options are given pipe-separated because a comma is the separator under test. EMPTY stands
# for the intentional blank choice that makes a dropdown start with nothing selected — it has
# to survive trimming, so it needs to be expressible here.
Then('the custom field options should be {string}') do |expected|
  expect(@cf.options).to eq(expected.split("|").map { |option| option == "EMPTY" ? "" : option })
end

Then('the first custom field option should be blank') do
  expect(@cf.options.first).to eq("")
end

Then('the custom field meta_data should be {string}') do |expected|
  expect(@cf.meta_data).to eq(expected)
end

# Simulates a row saved before the option lists were cleaned: the value still carries the
# leading space the old bare meta_data.split(",") gave it.
When('a KYC stores the legacy value {string} for custom field {string}') do |value, field_name|
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity, form_type: @form_type)
  @investor_kyc.json_fields[field_name] = value
end

Then('the custom field {string} should be required on that KYC') do |field_name|
  @investor_kyc.required_fields_for.map(&:name).should include(field_name)
end
