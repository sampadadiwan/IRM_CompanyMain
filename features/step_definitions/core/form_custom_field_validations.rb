# Browser-based step definitions for FormCustomField validation features.
# Uses Capybara for all UI interactions.

# ── Private helpers ────────────────────────────────────────────────────────────

def fcv_form_type(class_name)
  # Find or create an empty FormType for the given class — does NOT add FCFs.
  @entity.form_types.where(name: class_name, tag: "Default").first_or_initialize.tap do |ft|
    ft.save!(validate: false) if ft.new_record?
  end
end

# The error as drawn, not just its classes: a red border on the input and a red, regular-weight message. The theme
# once made the message a bold dark label and the border grey while the classes were all in place
def fcv_expect_red_error(input_css)
  styles = page.evaluate_script(<<~JS)
    (function() {
      var input = document.querySelector(#{input_css.to_json});
      var msg = input.parentElement.querySelector('.custom-field-error-message');
      var rgb = function(c) { return c.match(/[0-9]+/g).slice(0, 3).map(Number); };
      return { border: rgb(getComputedStyle(input).borderTopColor), color: rgb(getComputedStyle(msg).color),
               weight: parseInt(getComputedStyle(msg).fontWeight, 10) };
    })()
  JS
  # Red: the red channel well above green and blue
  red = ->(c) { c[0] > 150 && c[0] > c[1] + 60 && c[0] > c[2] + 60 }
  expect(red.call(styles["border"])).to be(true), "input border is not red: #{styles['border']}"
  expect(red.call(styles["color"])).to be(true), "message is not red: #{styles['color']}"
  expect(styles["weight"]).to be < 600
end

def fcv_parse_rules(rules_str)
  return {} if rules_str.blank?
  rules_str.split(",").each_with_object({}) do |pair, h|
    k, v = pair.split("=", 2)
    h[k.strip] = v.strip
  end
end

# ── Backend setup: FCF creation ────────────────────────────────────────────────

# Creates (or updates) a single persisted FCF with no constraints.
Given('the entity has a persisted {word} FCF named {string} for {string}') do |field_type, name, class_name|
  @form_type = fcv_form_type(class_name)
  @fcf = @form_type.form_custom_fields
                   .where(name: FormCustomField.to_name(name))
                   .first_or_initialize
  @fcf.assign_attributes(field_type: field_type,
                          position:   @form_type.form_custom_fields.count + 1)
  @fcf.save!
end

# Creates a persisted FCF with required: true.
Given('the entity has a persisted {word} FCF named {string} for {string} with required true') do |field_type, name, class_name|
  @form_type = fcv_form_type(class_name)
  @fcf = @form_type.form_custom_fields
                   .where(name: FormCustomField.to_name(name))
                   .first_or_initialize
  @fcf.assign_attributes(field_type: field_type,
                          position:   @form_type.form_custom_fields.count + 1,
                          required:   true)
  @fcf.save!
end

# Creates a persisted FCF with validation_rules parsed from "key=value,..." CSV.
Given('the entity has a persisted {word} FCF named {string} for {string} with validation_rules {string}') do |field_type, name, class_name, rules_str|
  @form_type = fcv_form_type(class_name)
  @fcf = @form_type.form_custom_fields
                   .where(name: FormCustomField.to_name(name))
                   .first_or_initialize
  @fcf.assign_attributes(field_type:       field_type,
                          position:         @form_type.form_custom_fields.count + 1,
                          validation_rules: fcv_parse_rules(rules_str))
  @fcf.save!
end

# ── Backend setup: investor creation ──────────────────────────────────────────

# Builds and saves an investor linked to @form_type, bypassing custom-field
# validation so the step works regardless of FCF required/rule settings.
# This prevents FactoryBot.create from failing when the FormType already has
# required custom fields.
Given('there is a test investor') do
  raise "Call a FCF setup step first so @form_type is defined" unless @form_type

  investor_entity = FactoryBot.create(:entity,
    name:        "Test Investor Entity #{SecureRandom.hex(4)}",
    entity_type: "Investment Fund")

  @investor = FactoryBot.build(:investor,
    investor_entity_id: investor_entity.id,
    entity_id:          @entity.id,
    investor_name:      "Test Investor")

  # Assign form_type so the edit page renders custom field inputs.
  @investor.form_type          = @form_type
  @investor.skip_cf_before_save = true  # skip both required-field and format checks
  @investor.save!
end

# ── FCF setup UI steps ─────────────────────────────────────────────────────────

When('I visit the form type edit page for {string}') do |class_name|
  @form_type ||= @entity.form_types.where(name: class_name, tag: "Default").last
  visit edit_form_type_path(@form_type)
end

# Opens the field's "More checks" (validation rules) in the custom form editor and keeps that block as @vr_panel for
# the scoped assertions below. The editor shows one field at a time and fetches a field's settings when it is opened
# (FormTypesController#field_pane), so the field is opened from the list first — in a browser: there is nothing to
# open without JavaScript.
When('I expand the validation rules panel for the {string} custom field') do |name|
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name))
  pane = find(".fcf-pane[data-fcf-key='#{fcf.id}']", visible: :all)
  find("[data-fcf-row][data-key='#{fcf.id}']").click
  # The checks start open when the field already has a rule; only open them when closed (waits for the settings)
  checks = pane.find("[data-fcf-checks]", visible: :all)
  pane.find("[data-fcf-checks-toggle]").click unless checks[:class].to_s.split.include?("open")
  @vr_panel = pane.find("[data-fcf-checks]", visible: :all)
end

# Visibility assertions driven by Stimulus fcf-setup controller.
# All use @vr_panel (a specific Element, not an ambiguous id selector).

Then('the date-range inputs should not be visible within that panel') do
  within(@vr_panel) do
    all(".fcf-vr-datefield", visible: :all).each do |el|
      expect(el).not_to be_visible,
        "Expected date-range input to be hidden for this field type but it was visible"
    end
  end
end

Then('the number-range inputs should be visible within that panel') do
  within(@vr_panel) do
    expect(page).to have_css(".fcf-vr-numberfield", visible: true)
  end
end

Then('the number-range inputs should not be visible within that panel') do
  within(@vr_panel) do
    # Number-only inputs: a row also meant for text fields (Unique) is rightly shown on a TextField
    all(".fcf-vr-numberfield:not(.fcf-vr-textfield)", visible: :all).each do |el|
      expect(el).not_to be_visible,
        "Expected number-range input to be hidden for this field type but it was visible"
    end
  end
end

Then('the text-length inputs should be visible within that panel') do
  within(@vr_panel) do
    expect(page).to have_css(".fcf-vr-textfield", visible: true)
  end
end

# Fills a validation rule input by its visible label text (more stable than IDs,
# which embed an unpredictable index in the form_custom_fields_attributes array).
When('I fill in the {string} validation input with {string}') do |label_text, value|
  within(@vr_panel) do
    fill_in label_text, with: value
  end
end

When('I save the form type') do
  # Was sleep(1) before the reload: wait for the save's response (page_load_helpers.rb)
  wait_for_page_after(timeout: 1) { click_on "Save" }
  @form_type.reload
end

Then('the {string} FCF should have validation rule {string} equal to {string}') do |name, rule_key, expected|
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name))
  fcf.reload
  actual = (fcf.validation_rules || {})[rule_key].to_s
  expect(actual).to eq(expected),
    "Expected validation_rules['#{rule_key}'] = #{expected.inspect}, got #{actual.inspect}"
end

# ── Data capture browser steps ─────────────────────────────────────────────────

When('I visit the investor edit page') do
  raise "No @investor found — add 'Given there is a test investor' step" unless @investor
  visit edit_investor_path(@investor)
end

# Sets a custom field value via JavaScript, bypassing browser-enforced HTML5
# constraints (maxlength, min, max, pattern). Selenium's fill_in sends keystrokes
# which ARE limited by maxlength — typing "TOOLONGVALUE" into a maxlength=5 input
# would only commit "TOOLO", defeating the server-side validation test.
def set_custom_field(page, field_name, value)
  field_id = "investor_properties_#{field_name}"
  # Strip min/max/pattern BEFORE assigning the value so Chrome's native date
  # picker does not silently ignore out-of-range values. We do this here rather
  # than only in I submit the investor form so the value is accepted by the DOM
  # before any input-event handlers run. Fire 'input' afterward so any Stimulus
  # controllers that track the field (e.g. locale-date sync) stay in sync.
  result = page.evaluate_script(<<~JS)
    (function() {
      var el = document.getElementById(#{field_id.to_json});
      if (!el) return { found: false };
      ['min', 'max', 'minlength', 'maxlength', 'pattern', 'data-fcf-format-pattern', 'data-fcf-pattern'].forEach(function(attr) {
        el.removeAttribute(attr);
      });
      el.value = #{value.to_json};
      el.dispatchEvent(new Event('input', { bubbles: true }));
      return { found: true, valueback: el.value };
    })()
  JS
  raise "Custom field #{field_id} not found in DOM" unless result["found"]
  raise "Value not accepted by browser: expected #{value.inspect}, got #{result["valueback"].inspect}" unless result["valueback"] == value
end

When('I fill in custom field {string} with {string}') do |field_name, value|
  set_custom_field(page, field_name, value)
end

When('I clear custom field {string}') do |field_name|
  set_custom_field(page, field_name, "")
end

When('I fill in custom field {string} with a date 1 year ago') do |field_name|
  set_custom_field(page, field_name, (Time.zone.today - 1.year).iso8601)
end

When("I fill in custom field {string} with today's date") do |field_name|
  set_custom_field(page, field_name, Time.zone.today.iso8601)
end

When('I submit the investor form') do
  # Strip HTML5 constraint attributes from ALL form inputs so the browser does not
  # block the submit. Server-side Rails validation is what's under test; client-side
  # constraints (required, min, max, minlength, maxlength, pattern) on ANY field —
  # including standard ones like primary_email which has required: true — would
  # swallow the submit event and prevent Rails validation from running at all.
  page.execute_script(<<~JS)
    document.querySelectorAll('form input, form select, form textarea').forEach(function(el) {
      ['required', 'min', 'max', 'minlength', 'maxlength', 'pattern',
       // the browser's format / textarea-pattern check (form_custom_fields_controller#textRuleFailure)
       'data-fcf-format-pattern', 'data-fcf-pattern'].forEach(function(attr) {
        el.removeAttribute(attr);
      });
      // ...and any verdict it already reached (form_custom_fields_controller#applyTextRule)
      if (el.setCustomValidity) el.setCustomValidity('');
    });
  JS
  # Was sleep(2): wait for the response page, so the next step's "I should see ..." reads the
  # result and not the form being left (labels like "required" are on both)
  wait_for_page_after(timeout: 2) { click_on "Save" }
end

Then('I should see {string} on the page') do |text|
  # Default wait (15s), not 5s: under parallel load a redirected page can take longer to render visibly
  expect(page).to have_content(text)
end

# ── Unique switch: offered only where the type's rules allow "unique" ──────────
# FormCustomField#validation_rules_consistent accepts "unique" only for TextField, TextArea, NumberField and Money.
# The switch was offered on every type since #1427, so turning it on for e.g. a Check box failed the whole save
# ("invalid keys for CheckBox: unique").

# Through the model's own setter: it stores true (the check box only shows ticked for true or "1", not "true")
Given('the {string} FCF has the Unique rule on') do |name|
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name))
  fcf.update!(vr_unique: "1")
end

# The row is display:none (fcf-setup) on a type that cannot be unique, so its label is not visible
Then('the Unique switch should be visible within that panel') do
  expect(@vr_panel).to have_css("label", exact_text: "Unique", visible: true)
end

Then('the Unique switch should not be visible within that panel') do
  expect(@vr_panel).to have_no_css("label", exact_text: "Unique", visible: true)
end

# Clicks the switch itself (its label wraps the hidden check box), as a person would
When('I turn on the Unique switch') do
  box = @vr_panel.find("input[type=checkbox][name$='[vr_unique]']", visible: :all)
  box.find(:xpath, "..").click
  expect(box).to be_checked
end

# Picks the type in the open field's Type dropdown by its label ("Check box", "Date", ...)
When('I change the type of the {string} custom field to {string}') do |name, type_label|
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name))
  find(".fcf-pane[data-fcf-key='#{fcf.id}']").find("[data-fcf-type]").select(type_label)
end

# The save went through: the editor shows no error box and the field holds the new type
Then('the {string} FCF should be saved as a {word} with no Unique rule') do |name, field_type|
  expect(page).to have_no_content("prohibited this form_type from being saved")
  fcf = @form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(name)).reload
  expect(fcf.field_type).to eq(field_type)
  expect(fcf.validation_rules || {}).not_to have_key("unique")
end

# ── Browser-side rule checks (form_custom_fields_controller#checkCustomFields) ─────────────────────────────────

# Typed as a person would — the input keeps its min/max/length/pattern (unlike set_custom_field)
When('I type {string} into custom field {string}') do |value, field_name|
  find("#investor_properties_#{field_name}").fill_in(with: value)
end

# Save with the form's rules left in place (unlike "I submit the investor form", which strips them)
When('I press Save on the investor form') do
  click_on "Save"
end

Then('the custom field {string} shows {string}') do |field_name, message|
  group = find("#investor_properties_#{field_name}").ancestor(".form-group")
  expect(group).to have_css(".custom-field-error-message", text: message)
  fcv_expect_red_error("#investor_properties_#{field_name}")
end

# The browser stopped the submit: still on the edit page, nothing stored
Then('the investor\'s custom field {string} was not saved') do |field_name|
  expect(page).to have_current_path(edit_investor_path(@investor))
  expect(@investor.reload.json_fields.to_h[field_name]).to be_blank
end

# FMT-H1 — the Format Shortcut select in the field's More checks
When('I pick {string} as the Format Shortcut') do |format|
  within(@vr_panel) { select format, from: "Format Shortcut" }
end

# UNQ-X1 — a second investor of the same firm, already holding the value (saved without the custom field checks)
Given('another investor of the firm holds {string} in custom field {string}') do |value, field_name|
  other_entity = FactoryBot.create(:entity, name: "Other Investor Entity #{SecureRandom.hex(4)}", entity_type: "Investment Fund")
  other = FactoryBot.build(:investor, investor_entity_id: other_entity.id, entity_id: @entity.id,
                                      investor_name: "Other Investor #{SecureRandom.hex(2)}")
  other.form_type = @form_type
  other.json_fields = (other.json_fields || {}).merge(field_name => value)
  other.skip_cf_before_save = true
  other.save!
end

# ── VAL-X1: the Valuation form ─────────────────────────────────────────────────────────────────────────────────

When('I type {string} into the valuation\'s custom field {string}') do |value, field_name|
  find("#valuation_properties_#{field_name}").fill_in(with: value)
end

Then('the valuation\'s custom field {string} shows {string}') do |field_name, message|
  group = find("#valuation_properties_#{field_name}").ancestor(".form-group")
  expect(group).to have_css(".custom-field-error-message", text: message)
  fcv_expect_red_error("#valuation_properties_#{field_name}")
end

Then('no valuation was saved for the portfolio company') do
  # Give a submit that was (wrongly) let through time to land before reading the DB
  expect(page).to have_current_path(%r{valuations/new})
  expect(Valuation.where(owner: @portfolio_company).count).to eq(0)
end

# ── TAB-*: checked on leaving the field ────────────────────────────────────────────────────────────────────────

# Focus the field and press Tab, as a person leaving it would (fires focusout)
When('I tab out of custom field {string}') do |field_name|
  find("#investor_properties_#{field_name}").send_keys(:tab)
end

Then('the custom field {string} shows no error') do |field_name|
  group = find("#investor_properties_#{field_name}").ancestor(".form-group")
  expect(group).to have_no_css(".custom-field-error-message")
end

# ── IMP-*: imports ─────────────────────────────────────────────────────────────────────────────────────────────

# Through the Upload screen, as a user would; the workbooks live in test/fixtures/files (not the public samples)
def fcv_upload_import(file, type, owner: nil)
  params = { 'import_upload[import_type]': type }
  # The fund's upload carries the fund as owner; the KYC upload (like its Upload link) carries none
  if owner
    params[:'import_upload[owner_id]'] = owner.id
    params[:'import_upload[owner_type]'] = owner.class.name
  end
  path = File.absolute_path("./test/fixtures/files/#{file}")
  visit(new_import_upload_path(params))
  fill_in("import_upload_name", with: "Custom field rules")
  attach_file("files[]", path, make_visible: true)
  wait_for_upload(path)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)
  @import_upload = ImportUpload.last
  ImportUploadJob.perform_now(@import_upload.id)
  @import_upload.reload
end

When('I upload {string} as a {string} import for the fund') do |file, type|
  fcv_upload_import(file, type, owner: @fund)
end

When('I upload {string} as a {string} import') do |file, type|
  fcv_upload_import(file, type)
end

Then('the import saved {string} rows and failed {string}') do |saved, failed|
  counts = [@import_upload.processed_row_count, @import_upload.failed_row_count]
  expect(counts).to eq([saved.to_i, failed.to_i]), "row errors: #{@import_upload.row_errors.inspect}"
end

Then('the import\'s errors include {string}') do |message|
  messages = (@import_upload.row_errors || []).pluck("message")
  expect(messages.any? { |m| m.include?(message) }).to be(true), "row errors: #{messages.inspect}"
end

Then('the only imported valuation has custom field {string} {string}') do |field_name, value|
  valuations = Valuation.where(import_upload_id: @import_upload.id).to_a
  expect(valuations.size).to eq(1)
  expect(valuations.first.json_fields[field_name].to_s).to eq(value)
end

Then('only {string} has an imported KYC') do |investor_name|
  names = InvestorKyc.where(import_upload_id: @import_upload.id).includes(:investor).map { |k| k.investor.investor_name }
  expect(names).to eq([investor_name])
end

# ── COND-X1: a conditional field ───────────────────────────────────────────────────────────────────────────────

# Shown only while the custom field condition_on holds value (eq / show), as the form type editor sets it
Given('the entity has a persisted {word} FCF named {string} for {string} shown when {string} is {string} with validation_rules {string}') do |field_type, name, class_name, condition_on, value, rules|
  form_type = fcv_form_type(class_name)
  form_type.form_custom_fields.create!(
    name: FormCustomField.to_name(name), label: name, field_type:, position: form_type.form_custom_fields.count + 1,
    condition_on:, condition_criteria: "eq", condition_params: value, condition_state: "show",
    validation_rules: fcv_parse_rules(rules)
  )
end

# ── WIZ-*: the Fund wizard ─────────────────────────────────────────────────────────────────────────────────────

Given('the entity has a persisted {word} FCF named {string} for {string} on step {string} with validation_rules {string}') do |field_type, name, class_name, step, rules|
  form_type = fcv_form_type(class_name)
  form_type.form_custom_fields.create!(
    name: FormCustomField.to_name(name), label: name, field_type:, step:,
    position: form_type.form_custom_fields.count + 1, validation_rules: fcv_parse_rules(rules)
  )
end

When('I start a new fund named {string}') do |name|
  visit(new_fund_path)
  fill_in("fund_name", with: name)
end

When('I type {string} into the fund\'s custom field {string}') do |value, field_name|
  find("#fund_properties_#{field_name}").fill_in(with: value)
end

When('I press Next on the fund wizard') do
  find(".setup-content", visible: true).find(".nextBtn").click
end

When('I close the wizard\'s error popup') do
  within("#validationErrorModal") { click_on("Close") }
  expect(page).to have_no_css("#validationErrorModal.show")
end

Then('the fund\'s custom field {string} shows {string}') do |field_name, message|
  group = find("#fund_properties_#{field_name}", visible: :all).ancestor(".form-group")
  expect(group).to have_css(".custom-field-error-message", text: message)
  fcv_expect_red_error("#fund_properties_#{field_name}")
end

# Step 1 is hidden by now, so the lookup includes hidden elements
Then('the fund\'s custom field {string} has no message') do |field_name|
  group = find("#fund_properties_#{field_name}", visible: :all).ancestor(".form-group", visible: :all)
  expect(group).to have_no_css(".custom-field-error-message", visible: :all)
end

Then('the fund wizard is still on step {int}') do |step|
  expect(page).to have_css("#step-#{step}", visible: true)
end

Then('the fund wizard is on step {int}') do |step|
  expect(page).to have_css("#step-#{step}", visible: true)
  expect(page).to have_no_css("#step-#{step - 1}", visible: true)
end
