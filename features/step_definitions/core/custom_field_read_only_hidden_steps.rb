# Steps for features/core/custom_field_read_only_hidden.feature. The FCF and investor setup steps
# (persisted FCF, "there is a test investor", visit/submit the investor form) are in form_custom_field_validations.rb.

Given('the {string} FCF is read only') do |name|
  @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).update!(read_only: true)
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

# Shown, and locked: a text input is readonly (still posted), a choice input is disabled
Then('custom field {string} is shown but cannot be changed') do |field_name|
  input = find("#investor_properties_#{field_name}", visible: true)
  expect(input[:readonly].present? || input.disabled?).to be(true)
end

Then('custom field {string} can be changed') do |field_name|
  input = find("#investor_properties_#{field_name}", visible: true)
  expect(input[:readonly]).to be_blank
  expect(input).not_to be_disabled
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
