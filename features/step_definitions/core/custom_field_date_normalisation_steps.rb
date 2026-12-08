# Steps for features/core/custom_field_date_normalisation.feature: Date custom fields are stored
# as YYYY-MM-DD on save. Worked examples in
# openspec/changes/fix-custom-field-date-money-filters/design.md#worked-examples

# The setup step skips the callback that links the commitment to its form type; a real commitment
# has one, and without it no custom-field check runs
Given('the capital commitment has the commitment form type') do
  @capital_commitment.update_column(:form_type_id, @form_type.id)
end

# A fresh copy of the commitment, saved with full validation (the setup step skips custom-field
# checks), with the value given exactly as ImportUtil#setup_custom_fields would store a cell
When('the capital commitment is saved with {string} set to {string} as an import stores it') do |name, value|
  @commitment = CapitalCommitment.find(@capital_commitment.id)
  @commitment.json_fields[name] = ImportUtil.sanitize_cell(value)
  @saved = @commitment.save
end

# What a spreadsheet date-time cell hands an import: a DateTime, which sanitize_cell turns to text
When('the capital commitment is saved with {string} set to the date-time {string} as an import stores it') do |name, value|
  @commitment = CapitalCommitment.find(@capital_commitment.id)
  @commitment.json_fields[name] = ImportUtil.sanitize_cell(DateTime.parse(value))
  @saved = @commitment.save
end

# Form, API or assistant tool: the value as given, no import clean-up
When('the capital commitment is saved with {string} set to {string}') do |name, value|
  @commitment = CapitalCommitment.find(@capital_commitment.id)
  @commitment.json_fields[name] = value
  @saved = @commitment.save
end

When('the capital commitment is validated without changes') do
  @commitment = CapitalCommitment.find(@capital_commitment.id)
  @saved = @commitment.valid?
end

Then('the commitment stores {string} as {string}') do |name, value|
  expect(@saved).to be(true), "save failed: #{@commitment.errors.full_messages.to_sentence}" if @commitment
  expect(CapitalCommitment.find(@capital_commitment.id).json_fields[name]).to eq(value)
end

Then('the commitment save fails with {string}') do |message|
  expect(@saved).to be(false)
  expect(@commitment.errors.full_messages).to include(message)
end

Then('the commitment still stores {string} as {string}') do |name, value|
  expect(CapitalCommitment.find(@capital_commitment.id).json_fields[name]).to eq(value)
end

Then('the commitment custom fields are not marked changed') do
  expect(@saved).to be(true), "invalid: #{@commitment.errors.full_messages.to_sentence}"
  expect(@commitment.json_fields_changed?).to be(false)
  expect(@commitment.changed).to eq([])
end

# The form's date box is typed in the locale format; its hidden input submits the ISO date
When('I edit the capital commitment and type {string} in the date {string}') do |date, label|
  visit(edit_capital_commitment_path(@capital_commitment))
  fill_in(label, with: date)
  click_on("Save")
  expect(page).to have_content("Capital commitment was successfully updated")
end

Then('the capital commitment page shows {string}') do |text|
  visit(capital_commitment_path(@capital_commitment))
  expect(page).to have_content(text)
end
