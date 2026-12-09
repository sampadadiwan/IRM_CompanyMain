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

# A firm whose only KYC forms are the Individual one and the older shared one - deletes the Non Individual form
# type the Background made (and the entity was seeded with). Its field name stays in @kyc_switch_forms, so steps can
# still check that field is absent.
Given("the entity has no Non Individual KYC form type") do
  FormType.where(entity_id: @entity.id, name: "NonIndividualKyc").destroy_all
end

# Saved as an IndividualKyc with the Individual form type, as a KYC created from the Individual link is
Given("there is an Individual KYC for the investor on the Individual form type") do
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   form_type: kyc_switch_form("individual")[:form_type])
  @investor_kyc.update_column(:type, "IndividualKyc")
  @investor_kyc = InvestorKyc.find(@investor_kyc.id)
end

# Same, with a value already saved in the Individual form's custom field (json_fields)
Given("there is an Individual KYC for the investor on the Individual form type with {string} in its custom field") do |value|
  step "there is an Individual KYC for the investor on the Individual form type"
  @investor_kyc.update_column(:json_fields, { kyc_switch_form("individual")[:field] => value })
end

# The New KYC dropdown's per-form-type Individual link (investor_kycs/_index.html.erb)
When("I open a new KYC for the investor from the Individual link with the Individual form type") do
  visit(new_investor_kyc_path('investor_kyc[investor_id]': @investor.id, 'investor_kyc[entity_id]': @entity.id,
                              'investor_kyc[kyc_type]': "Individual",
                              'investor_kyc[form_type_id]': kyc_switch_form("individual")[:form_type].id))
end

# A hand-edited URL like the one the Form select builds (?form_type_id=) - for a form the user may not pick
When("I visit the investor kyc edit form with the {string} form in the URL") do |key|
  visit(edit_investor_kyc_path(@investor_kyc, form_type_id: kyc_switch_form(key)[:form_type].id))
end

# A link that repeats the KYC's own type in ?kyc_type= (what the page's URL keeps after a switch). The edit page
# saves on this GET, so it must not move the KYC off its form when the type did not change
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
  # The KYC Type select first, so the page is loaded before checking the Form select is absent
  expect(page).to have_select("kyc_type")
  expect(page).to have_no_select("kyc_form_type", visible: :all)
end

# The edit switch saves the record: it is now a NonIndividualKyc on the Non Individual form type
Then("the KYC is saved as Non Individual on the Non Individual form type") do
  kyc = InvestorKyc.find(@investor_kyc.id)
  expect(kyc).to be_a(NonIndividualKyc)
  expect(kyc.kyc_type).to eq("non_individual")
  expect(kyc.form_type).to eq(kyc_switch_form("non individual")[:form_type])
end

# Picking a form only reloads the page: nothing is saved until Save
Then("the KYC is still saved on the {string} form type") do |key|
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end

# After a KYC Type switch back: the GET that switched saved the KYC before the page rendered, so no wait needed
Then("the KYC is back on the {string} form type") do |key|
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end

# After "I save the KYC form" (kyc_data.rb), which clicks Save without waiting: wait for the update's flash first
Then("the KYC is saved on the {string} form type") do |key|
  expect(page).to have_content("successfully")
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end
