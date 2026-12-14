# Steps for: features/kyc/kyc_type_switch_custom_fields.feature

# Every form type these scenarios create has one step-one TextField no other form type has. @kyc_switch_forms keys
# them by the name the steps use: "individual" / "non individual" for the Background's Default form types, the tag
# ("GIFT", "SEBI") for the extra ones, "shared" for an older generic InvestorKyc form type.
def create_kyc_switch_form(key, kyc_type_label, tag, field)
  form_type_name = "#{kyc_type_label.delete(' ')}Kyc"
  # A new entity may already have its Default KYC form types (tag is unique per entity + name): reuse them
  form_type = FormType.find_or_create_by!(entity: @entity, name: form_type_name, tag:)
  form_type.form_custom_fields.create!(name: field, label: field.humanize, field_type: "TextField",
                                       required: false, step: FormCustomField.steps[:one], position: 1)
  @kyc_switch_forms ||= {}
  @kyc_switch_forms[key] = { form_type:, field: }
end

def kyc_switch_form(key)
  @kyc_switch_forms.fetch(key)
end

# The two Default form types, one per KYC type
Given("the entity has an Individual KYC form type and a Non Individual KYC form type, each with its own custom field") do
  create_kyc_switch_form("individual", "Individual", FormType::DEFAULT_TAG, "ind_only_field")
  create_kyc_switch_form("non individual", "Non Individual", FormType::DEFAULT_TAG, "non_ind_only_field")
end

# A second form type for one KYC type - created after the Default one, so it is the "last" one
Given("the entity has another {string} KYC form type tagged {string} with the custom field {string}") do |kyc_type_label, tag, field|
  create_kyc_switch_form(tag, kyc_type_label, tag, field)
end

# An older generic form type (name InvestorKyc), from before KYCs were split into Individual / Non Individual
Given("the entity has an older shared KYC form type with the custom field {string}") do |field|
  create_kyc_switch_form("shared", "Investor", FormType::DEFAULT_TAG, field)
end

# An older KYC still on the generic form type
Given("there is an Individual KYC for the investor on the older shared form type") do
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   form_type: kyc_switch_form("shared")[:form_type])
  @investor_kyc.update_column(:type, "IndividualKyc")
  @investor_kyc = InvestorKyc.find(@investor_kyc.id)
end

# An older Non Individual KYC on the generic form type
Given("there is a Non Individual KYC for the investor on the older shared form type") do
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "non_individual",
                                                   form_type: kyc_switch_form("shared")[:form_type])
  @investor_kyc.update_column(:type, "NonIndividualKyc")
  @investor_kyc = InvestorKyc.find(@investor_kyc.id)
end

# Saved as an IndividualKyc with the Individual form type, as a KYC created from the Individual link is
Given("there is an Individual KYC for the investor on the Individual form type") do
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   form_type: kyc_switch_form("individual")[:form_type])
  @investor_kyc.update_column(:type, "IndividualKyc")
  @investor_kyc = InvestorKyc.find(@investor_kyc.id)
end

# A link that names no KYC type or form - what the KYC-required emails' Login to Access and an EOI's New KYC open
When("I open a new KYC for the investor from a link that names no KYC type") do
  @kyc_ids_before = InvestorKyc.where(investor_id: @investor.id).pluck(:id)
  visit(new_investor_kyc_path('investor_kyc[investor_id]': @investor.id, 'investor_kyc[entity_id]': @entity.id))
end

# The page a select used to reload with, on top of the New KYC menu item's URL
When("I reload the new KYC with KYC Type {string} and the {string} form in the URL") do |label, key|
  # The New KYC menu click navigates asynchronously: wait for the new KYC page, else current_url is still the
  # stakeholder page's
  expect(page).to have_current_path(%r{/investor_kycs/new}, url: false)
  uri = URI.parse(page.current_url)
  query = Rack::Utils.parse_query(uri.query).merge("kyc_type" => InvestorKyc.kyc_types.key(label),
                                                   "form_type_id" => kyc_switch_form(key)[:form_type].id.to_s)
  visit("#{uri.path}?#{Rack::Utils.build_query(query)}")
end

# A hand-edited URL like the one the Form select builds (?form_type_id=) - for a form the user may not pick
When("I visit the investor kyc edit form with the {string} form in the URL") do |key|
  visit(edit_investor_kyc_path(@investor_kyc, form_type_id: kyc_switch_form(key)[:form_type].id))
end

# A ?kyc_type= in the edit URL (what the old KYC Type switch reloaded with, and saved on): it must change nothing
When("I visit the investor kyc edit form with KYC Type {string} in the URL") do |label|
  visit(edit_investor_kyc_path(@investor_kyc, kyc_type: InvestorKyc.kyc_types.key(label)))
end

# Picking a type reloads the page (investor_kycs_controller.js kyc_type_changed); wait for the reloaded select
When("I change the KYC Type to {string}") do |label|
  select(label, from: "kyc_type")
  expect(page).to have_current_path(/kyc_type=#{InvestorKyc.kyc_types.key(label)}/, url: true)
  expect(page).to have_select("kyc_type", selected: label)
end

# Picking a form reloads the page with ?form_type_id= (investor_kycs_controller.js form_type_changed)
When("I pick the form {string}") do |tag|
  select(tag, from: "kyc_form_type")
  expect(page).to have_current_path(/form_type_id=#{kyc_switch_form(tag)[:form_type].id}/, url: true)
  expect(page).to have_select("kyc_form_type", selected: tag)
end

# The custom field renders as <type>_kyc[properties][<name>] on step 1 of the wizard
Then("I see the {string} custom field and not the {string} one") do |shown, hidden|
  # Matched on the name's end: the prefix is the KYC's class (individual_kyc[...] / non_individual_kyc[...]), not the
  # form type's, and a stale field could carry either
  expect(page).to have_css("[name$='[properties][#{kyc_switch_form(shown)[:field]}]']")
  expect(page).to have_no_css("[name$='[properties][#{kyc_switch_form(hidden)[:field]}]']", visible: :all)
end

# The value shown in that form's custom field on step 1
Then("the {string} custom field shows {string}") do |key, value|
  expect(find("[name$='[properties][#{kyc_switch_form(key)[:field]}]']").value).to eq(value)
end

# The Form select lists the tags in this order, with this one chosen
Then("the Form select offers {string} with {string} chosen") do |tags, chosen|
  expect(page).to have_select("kyc_form_type", options: tags.split(", "), selected: chosen)
end

Then("I see no Form select") do
  # The KYC Type select first, so the page is loaded before checking the Form select is absent. disabled: :all - it is
  # greyed out on an existing KYC
  expect(page).to have_select("kyc_type", disabled: :all)
  expect(page).to have_no_select("kyc_form_type", visible: :all)
end

# Picking a form only reloads the page: nothing is saved until Save
Then("the KYC is still saved on the {string} form type") do |key|
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end

# After "I save the KYC form" (kyc_data.rb), which clicks Save without waiting: wait for the update's flash first
Then("the KYC is saved on the {string} form type") do |key|
  expect(page).to have_content("successfully")
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end

# ── Frozen type and form (existing KYC) ──────────────────────────────────────────────────────────────────────────

# An existing KYC's KYC Type: a disabled select showing its type (_form.html.erb)
Then("the KYC Type is greyed out showing {string}") do |label|
  expect(page).to have_select("kyc_type", disabled: true, selected: label)
end

# An existing KYC's Form (staff, two or more forms for its type, or an older shared form): a disabled select with
# just the KYC's own form
Then("the Form is greyed out showing {string}") do |label|
  expect(page).to have_select("kyc_form_type", disabled: true, options: [label], selected: label)
end

# The KYC's STI type and kyc_type, read fresh
Then(/^the KYC is still (Individual|Non Individual)$/) do |label|
  kyc = InvestorKyc.find(@investor_kyc.id)
  expect(kyc.type).to eq("#{label.delete(' ')}Kyc")
  expect(kyc.kyc_type).to eq(InvestorKyc.kyc_types.key(label))
end

# A tampered page: the greyed-out selects re-enabled in the browser (devtools), the KYC Type set to another type and
# the Form given an option for another form and set to it - so Save posts both
When("in the browser I re-enable the KYC Type and Form and set them to {string} and the {string} form") do |label, key|
  form_type_id = kyc_switch_form(key)[:form_type].id
  page.execute_script(<<~JS, InvestorKyc.kyc_types.key(label), form_type_id)
    const [kycType, formTypeId] = arguments;
    const typeSelect = document.getElementById("kyc_type");
    typeSelect.disabled = false;
    typeSelect.value = kycType;
    const formSelect = document.getElementById("kyc_form_type");
    formSelect.disabled = false;
    formSelect.add(new Option("tampered", formTypeId));
    formSelect.value = String(formTypeId);
  JS
  expect(page).to have_select("kyc_type", disabled: false, selected: label)
end

# ── Update Only import rows ──────────────────────────────────────────────────────────────────────────────────────

# A one-row Update Only KYC sheet for @investor_kyc (found by investor, PAN and name), uploaded on the Upload KYC
# Details screen; the import job is then run. Kyc Type / Form Tag as given ("" leaves the cell blank)
When("I upload an Update Only KYC row for the KYC with Kyc Type {string} and Form Tag {string}") do |kyc_type, form_tag|
  kyc = InvestorKyc.find(@investor_kyc.id)
  path = Rails.root.join("tmp", "kyc_frozen_#{SecureRandom.hex(4)}.xlsx")
  package = Axlsx::Package.new
  package.workbook.add_worksheet(name: "KYCs") do |sheet|
    headers = ImportInvestorKyc::STANDARD_HEADERS
    values = { "Stakeholder" => kyc.investor.investor_name, "Investing Entity" => kyc.full_name, "Pan/Tax Id" => kyc.PAN,
               "Address" => kyc.address, "Correspondence Address" => kyc.corr_address, "Kyc Type" => kyc_type.presence,
               "Date Of Birth" => kyc.birth_date.to_s, "Update Only" => "Yes", "Send Kyc Form To User" => "No",
               "Form Tag" => form_tag.presence }
    sheet.add_row(headers)
    sheet.add_row(headers.map { |header| values[header] })
  end
  package.serialize(path.to_s)

  uploads_before = ImportUpload.count
  visit(new_import_upload_path("import_upload[import_type]" => "InvestorKyc", sample_upload: "INVESTOR_KYCS_SAMPLE"))
  fill_in("import_upload_name", with: "Frozen KYC type and form")
  attach_file("files[]", path.to_s, make_visible: true)
  wait_for_upload(path.to_s)
  click_on("Save")
  eventually { expect(ImportUpload.count).to be > uploads_before }
  ImportUploadJob.perform_now(ImportUpload.last.id)
  @kyc_import_upload = ImportUpload.last.reload
ensure
  FileUtils.rm_f(path) if path
end

# The row's error is in the upload's results sheet (import_result_rows, date_range_sanity.rb)
Then("the KYC import row fails with {string}") do |message|
  expect(@kyc_import_upload.failed_row_count.to_i).to eq(1)
  expect(import_result_rows(@kyc_import_upload).join(" ")).to include(message)
end

Then("the KYC import row succeeds") do
  expect(@kyc_import_upload.failed_row_count.to_i).to eq(0), [@kyc_import_upload.error_text, @kyc_import_upload.row_errors].inspect
end
