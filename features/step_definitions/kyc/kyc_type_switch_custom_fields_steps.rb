# Steps for: features/kyc/kyc_type_switch_custom_fields.feature

# Every form type these scenarios create has one step-one TextField no other form type has. @kyc_switch_forms keys
# them by the name the steps use: "individual" / "non individual" for the Background's Default form types, the tag
# ("GIFT", "SEBI") for the extra ones. param_key is the form's param prefix for that type (individual_kyc[...]).
def create_kyc_switch_form(key, kyc_type_label, tag, field)
  form_type_name = "#{kyc_type_label.delete(' ')}Kyc"
  # A new entity may already have its Default KYC form types (tag is unique per entity + name): reuse them
  form_type = FormType.find_or_create_by!(entity: @entity, name: form_type_name, tag:)
  form_type.form_custom_fields.create!(name: field, label: field.humanize, field_type: "TextField",
                                       required: false, step: FormCustomField.steps[:one], position: 1)
  @kyc_switch_forms ||= {}
  @kyc_switch_forms[key] = { form_type:, field:, param_key: form_type_name.underscore }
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

# Saved as an IndividualKyc with the Individual form type, as a KYC created from the Individual link is
Given("there is an Individual KYC for the investor on the Individual form type") do
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   form_type: kyc_switch_form("individual")[:form_type])
  @investor_kyc.update_column(:type, "IndividualKyc")
  @investor_kyc = InvestorKyc.find(@investor_kyc.id)
end

# The New KYC dropdown's per-form-type Individual link (investor_kycs/_index.html.erb)
When("I open a new KYC for the investor from the Individual link with the Individual form type") do
  visit(new_investor_kyc_path('investor_kyc[investor_id]': @investor.id, 'investor_kyc[entity_id]': @entity.id,
                              'investor_kyc[kyc_type]': "Individual",
                              'investor_kyc[form_type_id]': kyc_switch_form("individual")[:form_type].id))
end

# An LP hand-editing the URL the Form select would build
When("I visit the investor kyc edit form with the {string} form in the URL") do |key|
  visit(edit_investor_kyc_path(@investor_kyc, form_type_id: kyc_switch_form(key)[:form_type].id))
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
  shown_form = kyc_switch_form(shown)
  hidden_field = kyc_switch_form(hidden)[:field]
  expect(page).to have_field("#{shown_form[:param_key]}[properties][#{shown_form[:field]}]")
  # Either param prefix: a stale field could keep the old type's prefix or take the new one
  %w[individual_kyc non_individual_kyc].each do |param_key|
    expect(page).to have_no_field("#{param_key}[properties][#{hidden_field}]", visible: :all)
  end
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

# After "I save the KYC form" (kyc_data.rb), which clicks Save without waiting: wait for the update's flash first
Then("the KYC is saved on the {string} form type") do |key|
  expect(page).to have_content("successfully")
  expect(InvestorKyc.find(@investor_kyc.id).form_type).to eq(kyc_switch_form(key)[:form_type])
end
