# Steps for features/core/custom_field_read_only_hidden.feature. The FCF and investor setup steps
# (persisted FCF, "there is a test investor", visit/submit the investor form) are in form_custom_field_validations.rb.

Given('the {string} FCF is read only') do |name|
  @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).update!(read_only: true)
end

Given('the {string} FCF is read only and required') do |name|
  @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).update!(read_only: true, required: true)
end

Given('the {string} FCF is hidden') do |name|
  @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).update!(hidden: true)
end

# A Select must have its choices when it is created (FormCustomField validates meta_data)
Given('the entity has a persisted {word} FCF named {string} for {string} with the choices {string}') do |field_type, name, class_name, choices|
  @form_type = fcv_form_type(class_name)
  @fcf = @form_type.form_custom_fields.create!(name: FormCustomField.to_name(name), field_type:, meta_data: choices,
                                               position: @form_type.form_custom_fields.count + 1)
end

# Stored straight on the record, as an import or code would set it: the person filling the form never typed it
Given('the test investor has custom field {string} set to {string}') do |field_name, value|
  @investor.update_column(:json_fields, (@investor.json_fields || {}).merge(field_name => value))
end

# The wizard shows one step at a time, so these look at the input's attributes, not its visibility
Then('KYC custom field {string} can be changed by me') do |field_name|
  input = find("#individual_kyc_properties_#{field_name}", visible: :all)
  expect(input[:readonly]).to be_blank
  expect(input).not_to be_disabled
end

Then('KYC custom field {string} is locked for me') do |field_name|
  input = find("#individual_kyc_properties_#{field_name}", visible: :all)
  expect(input[:readonly].present? || input.disabled?).to be(true)
  # Required asks the team only: nothing for the investor's browser to block on
  expect(input[:required]).to be_blank
end

# A disabled select is not posted: the hidden input beside it carries the stored value
Then('KYC custom field {string} is locked for me, keeping {string}') do |field_name, value|
  expect(find("#individual_kyc_properties_#{field_name}", visible: :all)).to be_disabled
  expect(page).to have_css("input[type=hidden][name$='[properties][#{field_name}]'][value='#{value}']", visible: :all)
end

# Not visible, but the input is in the form (so its value is posted)
Then('custom field {string} is not shown') do |field_name|
  expect(page).to have_no_css("#investor_properties_#{field_name}", visible: true)
  expect(page).to have_css("#investor_properties_#{field_name}", visible: :hidden)
end

Then('the investor\'s custom field {string} is {string}') do |field_name, value|
  expect(page).to have_no_current_path(edit_investor_path(@investor))
  expect(@investor.reload.json_fields.to_h[field_name]).to eq(value)
end

Then('the {string} FCF cannot be both hidden and required') do |name|
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name))
  fcf.assign_attributes(hidden: true, required: true)
  expect(fcf).not_to be_valid
  expect(fcf.errors[:hidden]).to include("Hidden fields cannot be required")
end

Given('the {string} FCF is internal and required') do |name|
  @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).update!(internal: true, required: true)
end

Given('there is an individual KYC with custom field {string} set to {string}') do |field_name, value|
  @kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @entity.investors.first, form_type: @form_type, verified: false)
  @kyc.update_column(:json_fields, (@kyc.json_fields || {}).merge(field_name => value))
end

When('I visit that KYC\'s edit page') do
  visit(edit_investor_kyc_path(@kyc))
end

# The wizard shows one step at a time, so look for the hiding class rather than for visibility
Then('KYC custom field {string} is on the form') do |field_name|
  expect(page).to have_css("#individual_kyc_properties_#{field_name}", visible: :all)
  expect(page).to have_no_css(".hidden_form_field #individual_kyc_properties_#{field_name}", visible: :all)
end

Then('KYC custom field {string} is hidden from me') do |field_name|
  expect(page).to have_css(".hidden_form_field #individual_kyc_properties_#{field_name}", visible: :hidden)
  # Required asks the team only: nothing for the investor's browser to block on
  expect(page).to have_no_css("#individual_kyc_properties_#{field_name}[required]", visible: :all)
end

Then('a blank {string} is refused from the fund team but not from an investor') do |field_name|
  record = Investor.new(entity: @entity, form_type: @form_type)
  { "employee" => true, "investor" => false }.each do |role, refused|
    Current.user = User.new(curr_role: role)
    expect(record.required_fields_for.map(&:name).include?(field_name)).to be(refused)
  end
  Current.reset
end
