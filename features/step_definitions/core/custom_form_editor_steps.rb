# Steps for features/core/custom_form_editor.feature — the custom form edit page (form_types/_form,
# fcf_editor_controller.js): the fields listed by step on the left, one field's settings on the right.

# ── Helpers ────────────────────────────────────────────────────────────────────────────────────────────────────

# The field of the form under test with this label
def cfe_field(label)
  @form_type.form_custom_fields.reload.find_by!(label: label)
end

# The list row for a label (exact, so "Founder" never matches "Founder name")
def cfe_row_xpath(label)
  "//li[@data-fcf-row][.//div[contains(@class,'fcf-row-label')][normalize-space()='#{label}']]"
end

# What a field holds, with blank values treated alike: the page has always submitted "" for an empty box (and {} for
# no validation rules), which is not a change the editor made
def cfe_comparable(fcf)
  fcf.attributes.except("updated_at", "created_at").transform_values(&:presence)
end

# ── Setup ──────────────────────────────────────────────────────────────────────────────────────────────────────

# Starts the record type's Default form with exactly these fields (any the entity came with are removed)
Given('the {string} custom form has the fields:') do |class_name, table|
  @form_type = @entity.form_types.where(name: class_name, tag: "Default").first_or_initialize
  @form_type.save!(validate: false) if @form_type.new_record?
  @form_type.form_custom_fields.destroy_all
  table.hashes.each do |row|
    fcf = @form_type.form_custom_fields.create!(name: FormCustomField.to_name(row["label"]), label: row["label"],
                                                field_type: row["field_type"], meta_data: row["meta_data"].presence,
                                                step: row["step"])
    # Exact positions, whatever acts_as_list chose on create
    fcf.update_column(:position, row["position"].to_i)
  end
end

# A calculation: hidden from users who are not CapHive support, so the editor never shows or submits it
Given('the {string} custom form also has a hidden calculation field at position {int}') do |_class_name, position|
  @hidden_fcf = @form_type.form_custom_fields.new(name: "calc_total", label: "Calc total", field_type: "Calculation", meta_data: "1")
  @hidden_fcf.save!(validate: false)
  @hidden_fcf.update_column(:position, position)
end

Given('the {string} custom form\'s {string} field has the older type {string}') do |_class_name, label, field_type|
  cfe_field(label).update_column(:field_type, field_type)
end

Given('I note every field of the {string} custom form') do |_class_name|
  @cfe_before = @form_type.form_custom_fields.reload.order(:id).map { |fcf| cfe_comparable(fcf) }
end

# ── The page ───────────────────────────────────────────────────────────────────────────────────────────────────

When('I open the custom form editor for {string}') do |_class_name|
  visit edit_form_type_path(@form_type)
  expect(page).to have_css(".fcf-editor.fcf-ready")
end

When('I save the custom form') do
  click_on "Save"
  expect(page).to have_content("Form type was successfully updated")
  @form_type.reload
end

When('I save the custom form expecting an error') do
  click_on "Save"
  expect(page).to have_content("prohibited this form_type from being saved")
  expect(page).to have_css(".fcf-editor.fcf-ready")
end

When('I open the {string} field in the form editor') do |label|
  find(:xpath, cfe_row_xpath(label)).click
  expect(page).to have_css(".fcf-pane.active [data-fcf-label]")
  expect(find(".fcf-pane.active [data-fcf-label]").value).to eq(label)
end

Then('the form editor lists {string} under {string}') do |labels, heading|
  rows = all(:xpath, "//div[@data-fcf-step-head][span[1][normalize-space()='#{heading}']]/following-sibling::ul[1]//div[contains(@class,'fcf-row-label')]")
  expect(rows.map { |row| row.text.strip }).to eq(labels.split(",").map(&:strip))
end

Then('the form editor shows the {string} field\'s settings only') do |label|
  expect(page).to have_css(".fcf-pane", count: 1)
  expect(find(".fcf-pane.active [data-fcf-label]").value).to eq(label)
end

Then('the form editor shows {string}') do |text|
  expect(find("[data-fcf-editor-target='dirty']")).to have_text(text)
end

When('I follow the {string} breadcrumb') do |text|
  find(".breadcrumb a", text: text, exact_text: true).click
end

# ── One field's settings ───────────────────────────────────────────────────────────────────────────────────────

When('I add the choice {string} in the form editor') do |choice|
  within(".fcf-pane.active") do
    input = find(".fcf-chip-input")
    input.fill_in(with: choice)
    input.send_keys(:enter)
    expect(page).to have_css(".fcf-chip", text: choice)
  end
end

When('I remove the choice {string} in the form editor') do |choice|
  within(".fcf-pane.active") do
    find(".fcf-chip", text: choice, exact_text: true).find(".fcf-chip-x").click
    expect(page).to have_no_css(".fcf-chip", text: choice, exact_text: true)
  end
end

Then('the form editor preview offers {string}') do |choices|
  within(".fcf-pane.active [data-fcf-preview]") do
    expect(all("option").map(&:text)).to eq(choices.split(",").map(&:strip))
  end
end

When('I pick {int} decimal places in the form editor') do |places|
  within(".fcf-pane.active") { find("[data-fcf-number-precision]").select(places.to_s) }
end

When('I set the form editor condition to {string} {string} {string}') do |field, criteria, value|
  within(".fcf-pane.active") do
    find("[data-fcf-condition-on]").select(field)
    find("select[name$='[condition_criteria]']").select(criteria)
    find("[data-fcf-condition-value]").fill_in(with: value)
  end
end

When('I make the field visible only to me in the form editor') do
  within(".fcf-pane.active") do
    find("[data-fcf-visible-mode]").select("Only these users…")
    find("[data-fcf-user-picker] label", text: @user.email).click
    expect(page).to have_css("[data-fcf-user-picker] .fcf-chip", text: @user.email)
  end
end

# The switches are the app's ios-toggle: the real checkbox is hidden, its slider is clicked
When('I turn on {string} in the form editor') do |flag|
  within(".fcf-pane.active") do
    checkbox = find("input[type=checkbox][data-fcf-flag='#{flag}']", visible: :all)
    find("input[type=checkbox][data-fcf-flag='#{flag}'] + .ios-toggle-slider").click unless checkbox.checked?
  end
end

# Waiting matchers: the switches change on a click's change event, so a one-off read can come too early
Then('the form editor has both {string} and {string} on') do |first, second|
  within(".fcf-pane.active") do
    [first, second].each { |flag| expect(page).to have_css("input[type=checkbox][data-fcf-flag='#{flag}']:checked", visible: :all) }
  end
end

Then('the form editor has {string} on and {string} off') do |on, off|
  within(".fcf-pane.active") do
    expect(page).to have_css("input[type=checkbox][data-fcf-flag='#{on}']:checked", visible: :all)
    expect(page).to have_no_css("input[type=checkbox][data-fcf-flag='#{off}']:checked", visible: :all)
  end
end

When('I add the field {string} in the form editor') do |label|
  click_on "Add Field"
  within(".fcf-pane.active") { find("[data-fcf-label]").fill_in(with: label) }
end

Then('the form editor\'s stored name for the new field is {string}') do |name|
  within(".fcf-pane.active") { expect(find("[data-fcf-name-input]").value).to eq(name) }
end

When('I change the form editor label to {string}') do |label|
  within(".fcf-pane.active") { find("[data-fcf-label]").fill_in(with: label) }
end

Then('the form editor label is {string}') do |label|
  expect(find(".fcf-pane.active [data-fcf-label]").value).to eq(label)
end

# Drag one row onto another: dropped on the lower half it goes below. The target is first scrolled to the middle of
# the screen: Playwright only scrolls it just into view, which can leave it under the sticky Save bar, and the drop
# then lands on the bar instead of the row.
When('I drag {string} below {string} in the form editor') do |dragged, target|
  # The editor's own HTML5 drag events, fired on the two rows: dragstart on the dragged row, then dragover + drop on
  # the lower part of the target row, which is what the drop handler reads ("after" = below the row's middle).
  # Playwright's mouse drag_to used to do this, but the field list scrolls in its own container: when the target
  # needed bringing into view, Playwright scrolled that container between mouse-down and mouse-move, Chromium never
  # started a drag, and the step silently did nothing ("1 unsaved change" never appeared). Diagnosed 2026-11-09:
  # mousedown/mouseup fired, dragstart never did. The editor's drop handling (move, renumber, unsaved count) runs
  # exactly as for a real drag.
  page.execute_script(<<~JS, cfe_row_xpath(dragged), cfe_row_xpath(target))
    const [draggedXpath, targetXpath] = arguments
    const row = (xpath) => document.evaluate(xpath, document, null, XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue
    const source = row(draggedXpath)
    const goal = row(targetXpath)
    goal.scrollIntoView({ block: "center", behavior: "instant" })
    const box = goal.getBoundingClientRect()
    const transfer = new DataTransfer()
    const fire = (el, type, y) => el.dispatchEvent(new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer: transfer, clientX: box.left + 40, clientY: y }))
    fire(source, "dragstart", source.getBoundingClientRect().top + 5)
    fire(goal, "dragover", box.bottom - 4)
    fire(goal, "drop", box.bottom - 4)
  JS
end

When('I drag {string} onto the {string} heading in the form editor') do |dragged, heading|
  # The editor's own HTML5 drag events, as in the reorder step above and for the same reason: Playwright's drag_to
  # scrolls the field list's own container between mouse-down and mouse-move, Chromium never starts a drag, and the
  # drop silently does nothing — the field then saves on its old step. The heading's drop handler ignores the
  # pointer position, so the event coordinates only need to land on the heading.
  head_xpath = "//div[@data-fcf-step-head][span[1][normalize-space()='#{heading}']]"
  page.execute_script(<<~JS, cfe_row_xpath(dragged), head_xpath)
    const [draggedXpath, headXpath] = arguments
    const node = (xpath) => document.evaluate(xpath, document, null, XPathResult.FIRST_ORDERED_NODE_TYPE, null).singleNodeValue
    const source = node(draggedXpath)
    const head = node(headXpath)
    head.scrollIntoView({ block: "center", behavior: "instant" })
    const box = head.getBoundingClientRect()
    const transfer = new DataTransfer()
    const fire = (el, type, y) => el.dispatchEvent(new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer: transfer, clientX: box.left + 20, clientY: y }))
    fire(source, "dragstart", source.getBoundingClientRect().top + 5)
    fire(head, "dragover", box.top + 5)
    fire(head, "drop", box.top + 5)
  JS
  # Fail here, not after Save, if the drop did not move the row under that heading
  expect(page).to have_xpath("#{head_xpath}/following-sibling::ul[1]//div[contains(@class,'fcf-row-label')][normalize-space()='#{dragged}']")
end

# ── What was stored ────────────────────────────────────────────────────────────────────────────────────────────

Then('every field of the {string} custom form is unchanged') do |_class_name|
  after = @form_type.form_custom_fields.reload.order(:id).map { |fcf| cfe_comparable(fcf) }
  expect(after).to eq(@cfe_before)
end

Then('the {string} field\'s meta data is {string}') do |label, meta_data|
  expect(cfe_field(label).meta_data).to eq(meta_data)
end

Then('the {string} custom form\'s fields are ordered {string}') do |_class_name, labels|
  expected = labels.split(",").map(&:strip)
  ordered = @form_type.form_custom_fields.reload.where(label: expected).order(:position).pluck(:label)
  expect(ordered).to eq(expected)
end

Then('the hidden calculation field is still at position {int}') do |position|
  expect(@hidden_fcf.reload.position).to eq(position)
end

Then('the {string} field is hidden') do |label|
  expect(cfe_field(label).hidden).to be(true)
end

Then('the {string} field is on step {string}') do |label, step|
  expect(cfe_field(label).step).to eq(step)
end

Then('the {string} field shows only when {string} {string} {string}') do |label, condition_on, criteria, value|
  fcf = cfe_field(label)
  expect([fcf.condition_on, fcf.condition_criteria, fcf.condition_params]).to eq([condition_on, criteria, value])
end

Then('the {string} field is shown only to me') do |label|
  expect(cfe_field(label).show_user_ids).to eq(@user.id.to_s)
end

Then('the {string} custom form has a field {string} placed last') do |_class_name, name|
  fields = @form_type.form_custom_fields.reload
  expect(fields.find_by!(name: name).position).to eq(fields.maximum(:position))
end

Then('the {string} custom form has no field {string}') do |_class_name, name|
  expect(@form_type.form_custom_fields.reload.where(name: name)).not_to exist
end

Then('the {string} field\'s type is {string}') do |label, field_type|
  expect(cfe_field(label).field_type).to eq(field_type)
end

# ── Large forms (FTE-H1, FTE-H2, FTE-H3, FTE-E1) ───────────────────────────────────────────────────────────────

# The field's "More information" (FormCustomField#info, plain text)
Given('the {string} custom form\'s {string} field has the information {string}') do |_class_name, label, text|
  cfe_field(label).update_column(:info, text)
end

Given('the {string} custom form\'s {string} field shows only when {string} {string} {string}') do |_class_name, label, condition_on, criteria, value|
  cfe_field(label).update_columns(condition_on:, condition_criteria: criteria, condition_params: value, condition_state: "show")
end

# Trix editors anywhere in the custom form editor, hidden panes included (there should be none: each one started on
# load costs a full-page layout)
Then('the form editor has {int} rich text editor(s)') do |count|
  expect(page).to have_css(".fcf-editor trix-editor", count:, visible: :all)
end

# The open field's "More information" box is open (it holds text) and shows that text
Then('the open field\'s more information shows {string}') do |text|
  expect(find(".fcf-pane.active [data-fcf-info-text]").value).to eq(text)
end

Then('the form editor shows no unsaved changes') do
  expect(find("[data-fcf-editor-target='dirty']", visible: :all).text.strip).to eq("")
end

When('I write {string} as the field\'s more information in the form editor') do |text|
  within(".fcf-pane.active") do
    click_on "More information about this field"
    find("[data-fcf-info-text]").fill_in(with: text)
  end
end

Then('the {string} field\'s information is {string}') do |label, text|
  expect(cfe_field(label).info).to eq(text)
end

# The record's own form: a new stakeholder of this entity, with the Investor custom form's fields
When('I open the new investor form') do
  visit new_investor_path('investor[entity_id]': @entity.id)
  expect(page).to have_css("label", text: "Founder")
end

# The ⓘ rendered right after the field's label (FormTypeHelper#custom_field_info_icon)
When('I hover the information icon beside {string}') do |label|
  find(:xpath, "//label[normalize-space()='#{label}']/following-sibling::i[contains(@class,'ti-info-triangle')][1]").hover
end

# Shown as text: the typed tags appear as characters, and no element is made from them
Then('the tooltip reads {string} with no markup rendered') do |text|
  tip = find(".tooltip.field-info-tooltip .tooltip-inner")
  expect(tip.text).to eq(text)
  expect(tip).to have_no_css("b")
end

# Settings in the page: the open field's (fetched once it is opened), none of the others' — they hold only their id,
# position and step until opened (FormTypesController#field_pane)
Then('only the open field\'s settings are in the page') do
  expect(page).to have_css(".fcf-pane.active [data-fcf-label]")
  expect(page).to have_css(".fcf-pane [data-fcf-label]", count: 1, visible: :all)
  expect(page).to have_css(".fcf-pane[data-fcf-loaded='false']", minimum: 1, visible: :all)
end

Then('{int} fields\' settings are in the page') do |count|
  expect(page).to have_css(".fcf-pane [data-fcf-label]", count:, visible: :all)
end

# ── Field settings load when opened (LP-*) ───────────────────────────────────────────────────────────────────────

# ?debug=1: CapHive support's view — the stored name is editable and a Support section shows
When('I open the custom form editor for {string} with debug on') do |_class_name|
  visit edit_form_type_path(@form_type, debug: 1)
  expect(page).to have_css(".fcf-editor.fcf-ready")
end

When('I clear the stored name in the form editor') do
  within(".fcf-pane.active") do
    find("[data-fcf-name-input]").fill_in(with: "")
    # Leaving the box is what client_side_validations validates on
    find("[data-fcf-label]").click
  end
end

# client_side_validations' inline message (ActionView form builder: .field_with_errors + label.message)
Then('the open field shows the error {string} before saving') do |message|
  expect(page).to have_css(".fcf-pane.active .field_with_errors label.message", text: message)
end

Then('the form editor\'s Only when offers {string}') do |labels|
  # The open field's settings may still be arriving
  select = find(".fcf-pane.active [data-fcf-condition-on]")
  options = select.all("option").map { |o| o.text.strip }
  expect(options).to eq(["— always —"] + labels.split(",").map(&:strip))
end

Then('the open field shows the Support settings and an editable stored name') do
  within(".fcf-pane.active") do
    expect(page).to have_css("h6", text: "Support")
    expect(page).to have_css("[data-fcf-name-input]")
  end
end

# LP-X1 — the browser asks for the settings URL directly (a non-support user; the editor never lists this field)
When('I fetch the hidden calculation field\'s settings by URL') do
  visit field_pane_form_type_path(@form_type, field_id: @hidden_fcf.id)
end

# LP-X2 — a form type and field of a firm the user does not belong to
Given('another firm has a custom form with a field {string}') do |label|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  @other_form_type = other.form_types.create!(name: "Investor", tag: "Default")
  @other_fcf = @other_form_type.form_custom_fields.create!(name: FormCustomField.to_name(label), label:, field_type: "TextField")
end

When('I fetch that firm\'s field settings by URL') do
  visit field_pane_form_type_path(@other_form_type, field_id: @other_fcf.id)
end

# ── The single-field editor (form_custom_fields/_form) — a field row's Edit on the FormType show page ─────────────

When('I open the custom form\'s page for {string}') do |_class_name|
  visit form_type_path(@form_type)
end

# The row's Edit loads the field's settings into the fcf_edit_panel turbo frame
When('I edit the {string} field from the custom form\'s page') do |label|
  within("#fcf_row_#{cfe_field(label).id}") { find("a[data-turbo-frame='fcf_edit_panel']").click }
  expect(page).to have_css("#fcf_edit_panel .fcf-editor.fcf-ready")
end

# SFE-H1 — one pane, open, with no field list and no Remove (that editor saves one field, never deletes it)
Then('the inline field editor shows the {string} field\'s settings only') do |label|
  within("#fcf_edit_panel") do
    expect(page).to have_css(".fcf-pane.active", count: 1)
    expect(find(".fcf-pane.active [data-fcf-label]").value).to eq(label)
    expect(page).to have_no_css("[data-fcf-editor-target='list']")
    expect(page).to have_no_button("Remove field")
  end
end

# Save goes through FormCustomFieldsController#update (turbo stream): the row is replaced and the panel cleared
When('I save the inline field editor') do
  within("#fcf_edit_panel") { click_on "Save" }
  expect(page).to have_no_css("#fcf_edit_panel .fcf-editor")
end

Then('the custom form\'s page row for {string} shows {string}') do |label, text|
  # normalize_ws: the row lays each label and its value out as separate flex items ("Checks:" | "Max length 5"),
  # which the browser's visible text separates with a line break, not a space
  expect(find("#fcf_row_#{cfe_field(label).id}")).to have_text(text, normalize_ws: true)
end

# ── Names that are already standard fields ─────────────────────────────────────────────────────────────────────

# NC-E1 / NC-H1 — as fields saved before FormCustomField#name_not_a_column existed (21 on the production copy)
Given('the {string} custom form has a field {string} saved before the name check') do |_class_name, name|
  @form_type.form_custom_fields.create!(name:, label: name.titleize, field_type: "TextField", step: "end",
                                        position: 20, skip_column_clash_check: true)
end

Then('the form editor flags {string} as named like a standard field') do |label|
  expect(find(:xpath, cfe_row_xpath(label))).to have_css("i.ti-alert-triangle")
end

Then('the open field warns it is also a standard field of {string}') do |class_name|
  expect(find(".fcf-pane.active [data-fcf-clash-note]")).to have_text("is also a standard field of #{class_name.titleize}")
end

When('I follow {string} in the open field') do |link|
  within(".fcf-pane.active") { click_on link }
  expect(page).to have_css("#rename_fcf")
end

Then('the rename card\'s old name is {string}') do |name|
  expect(find("#rename_fcf input[name='old_name']").value).to eq(name)
end

When('I rename it to {string} on the rename card') do |new_name|
  within("#rename_fcf") do
    find("input[name='new_name']").fill_in(with: new_name)
    find("button[type='submit']").click
  end
end

When('I open the rename card of the {string} custom form') do |_class_name|
  visit edit_form_type_path(@form_type, debug: 1)
  expect(page).to have_css("#rename_fcf")
end

When('I rename {string} to {string} on the rename card') do |old_name, new_name|
  within("#rename_fcf") do
    find("input[name='old_name']").fill_in(with: old_name)
    find("input[name='new_name']").fill_in(with: new_name)
    find("button[type='submit']").click
  end
end

Then('the {string} custom form has a field {string}') do |_class_name, name|
  expect(@form_type.form_custom_fields.reload.where(name: name)).to exist
end

# SFE-H1 — the panel sits above the list; a short test form does not scroll, so the page is made tall first
When('I scroll to the bottom of a long custom form\'s page') do
  page.execute_script("document.body.style.paddingBottom = '3000px'; window.scrollTo(0, document.body.scrollHeight)")
end

Then('the inline field editor is scrolled into view') do
  # Smooth scrolling: wait until the panel's top is on screen
  in_view = "(function(){ var r = document.getElementById('fcf_edit_panel').getBoundingClientRect(); " \
            "return r.top >= 0 && r.top < window.innerHeight })()"
  Timeout.timeout(5) { sleep 0.1 until page.evaluate_script(in_view) }
end

Then('the page says the {string} custom field was saved') do |label|
  expect(page).to have_css("#user_alert", text: "Custom field \"#{label}\" was saved.")
end

# SFE-H2 — More checks start folded unless the field has a rule
When('I set the {string} check to {string} in the inline field editor') do |check, value|
  # The editor scrolls itself into view (smooth) on open: let that finish, then bring the link clear of the sticky
  # Save bar, or the click lands while the page is still moving
  step "the inline field editor is scrolled into view"
  within("#fcf_edit_panel .fcf-pane.active") do
    unless find("[data-fcf-checks]", visible: :all)[:class].to_s.split.include?("open")
      toggle = find("[data-fcf-checks-toggle]")
      page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", toggle)
      toggle.click
    end
    fill_in check, with: value
  end
end
