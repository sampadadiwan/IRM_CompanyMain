# Steps for features/core/kyc_step_labels.feature. @ckyc_kra_kyc comes from
# "the investor has an unverified KYC with PAN ..." (ckyc_kra_errors_steps.rb).

When('I open the edit page of the KYC') do
  visit(edit_investor_kyc_path(@ckyc_kra_kyc))
end

When("I rename step {string} of the KYC's form type to {string}") do |step_key, label|
  visit(edit_step_labels_form_type_path(@ckyc_kra_kyc.reload.form_type))
  fill_in("form_type_step_labels_#{step_key}", with: label)
  click_on("Save Labels")
end

When("I open the Step Labels screen of the KYC's form type") do
  visit(edit_step_labels_form_type_path(@ckyc_kra_kyc.reload.form_type))
end

Then('the KYC form step tabs read {string}') do |labels|
  # Each step panel carries its own copy of the row: read the distinct step names in order
  names = all("[data-testid='kyc-wizard-steps'] .step-tab-label", visible: :all).map { |el| el.text(:all).strip }.uniq
  expect(names.first(labels.split(", ").size)).to eq(labels.split(", "))
end

Then('the step label boxes show the defaults {string}, {string}, {string} and {string}') do |*defaults|
  defaults.each { |default| expect(page).to have_css("input[placeholder='#{default}']") }
end

Then("the KYC's form type rejects the step labels {string} => {string}") do |key, label|
  form_type = @ckyc_kra_kyc.reload.form_type
  form_type.step_labels = { key => label }
  expect(form_type).not_to be_valid
  expect(form_type.errors[:step_labels]).to be_present
end

Then("step {string} of the KYC's form type is named {string}") do |step_key, label|
  # The save is a Turbo request: give it a moment to land before reading the record
  form_type = @ckyc_kra_kyc.reload.form_type
  saved = 50.times.any? { form_type.reload.custom_step_label(step_key) == label || (sleep(0.1) && false) }
  expect(saved).to be(true), "step #{step_key} label is #{form_type.reload.custom_step_label(step_key).inspect}"
end
