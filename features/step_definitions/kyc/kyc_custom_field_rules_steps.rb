# Steps for features/kyc/kyc_custom_field_rules.feature (KYC-X1..X3, KYC-H1)

def kyc_rules_form_type
  @kyc_rules_form_type ||= FormType.where(entity: @entity, name: "InvestorKyc", tag: "Rules").first_or_create!
end

def kyc_rules_add_field(label, step, rules: {}, required: false)
  kyc_rules_form_type.form_custom_fields.create!(
    name: FormCustomField.to_name(label), label:, field_type: "TextField", step:, required:,
    position: kyc_rules_form_type.form_custom_fields.count + 1, validation_rules: rules
  )
end

# The custom field's input on the KYC form, by the end of its name: the KYC is an STI subclass (IndividualKyc, ...),
# so the form's param key is not always investor_kyc
def kyc_rules_input_css(field_name)
  "[name$='[properties][#{field_name}]']"
end

Given('the KYC form has a {string} custom field on step {string} with validation_rules {string}') do |label, step, rules|
  kyc_rules_add_field(label, step, rules: fcv_parse_rules(rules))
end

Given('the KYC form has a required {string} custom field on step {string}') do |label, step|
  kyc_rules_add_field(label, step, required: true)
end

# The form type is set on the KYC, so setup_form_type (which fills only a nil one) keeps it. Saved without
# validation, as a fund user's partial KYC is - a required custom field is left empty (KYC-H1)
Given('there is a KYC for the investor using that form') do
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor, form_type: kyc_rules_form_type)
  @investor_kyc.save!(validate: false)
end

When('I type {string} into the KYC custom field {string}') do |value, field_name|
  find(kyc_rules_input_css(field_name)).fill_in(with: value)
end

When('I press Next on the KYC form') do
  find(".setup-content", visible: true).find(".nextBtn").click
end

# Next until the step with Save shows (steps 1 and 2 have only standard fields here)
When('I go to the last step of the KYC form') do
  5.times do
    break if page.has_button?("Save", wait: 1)

    find(".setup-content", visible: true).find(".nextBtn").click
  end
  expect(page).to have_button("Save")
end

When('I press Save on the KYC form') do
  click_on("Save")
end

# Takes the browser's checks off every custom field first, so the value reaches the server (KYC-X3)
When('I press Save on the KYC form without the browser checks') do
  page.execute_script(<<~JS)
    document.querySelectorAll('.custom_field').forEach(function(el) {
      ['data-fcf-format-pattern', 'data-fcf-pattern'].forEach(function(attr) { el.removeAttribute(attr); });
      if (el.setCustomValidity) el.setCustomValidity('');
    });
  JS
  wait_for_page_after(timeout: 5) { click_on("Save") }
end

Then('the KYC custom field {string} shows {string}') do |field_name, message|
  group = find(kyc_rules_input_css(field_name)).ancestor(".form-group")
  expect(group).to have_css(".custom-field-error-message", text: message)
  fcv_expect_red_error(kyc_rules_input_css(field_name))
end

Then('the KYC form is still on step {int}') do |step|
  expect(page).to have_css("#step-#{step}", visible: true)
  expect(page).to have_no_css("#step-#{step + 1}", visible: true)
end

Then('the KYC form shows the error {string}') do |message|
  expect(page).to have_css(".alert-danger", text: message)
end

Then('the KYC custom field {string} was not saved') do |field_name|
  # A submit that was let through lands on the show page with a "saved" notice
  expect(page).to have_no_content("successfully saved", wait: 2)
  expect(@investor_kyc.reload.json_fields.to_h[field_name]).to be_blank
end

Then('the KYC custom field {string} was saved as {string}') do |field_name, value|
  expect(page).to have_content("successfully saved")
  expect(@investor_kyc.reload.json_fields.to_h[field_name]).to eq(value)
end
