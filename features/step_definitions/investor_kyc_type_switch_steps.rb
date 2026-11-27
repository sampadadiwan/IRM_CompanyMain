# Steps for features/core/investor_kyc_type_switch.feature
# (openspec/changes/fix-kyc-type-switch-form-type)

def kts_form_type(name, tag, entity: @entity)
  FormType.find_by!(entity:, name:, tag:)
end

def kts_create_form_type(entity, name, tag, label)
  # A new entity's setup already seeds a "Default" form type per KYC type: reuse it
  form_type = FormType.find_or_create_by!(entity:, name:, tag:)
  position = form_type.form_custom_fields.maximum(:position).to_i + 1
  FormCustomField.create!(form_type:, name: label.parameterize(separator: "_"), label:, field_type: "TextField", position:)
  form_type
end

Given("my firm has a {string} KYC form type tagged {string} with the field {string}") do |name, tag, label|
  kts_create_form_type(@entity, name, tag, label)
end

Given("my firm has no {string} KYC form types") do |name|
  FormType.where(entity: @entity, name:).destroy_all
end

Given("another firm has a {string} KYC form type tagged {string} with the field {string}") do |name, tag, label|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  @kts_other_form_type = kts_create_form_type(other, name, tag, label)
end

Given("the investor has an individual KYC on the {string} form type tagged {string}") do |name, tag|
  @investor_kyc = create_journey_kyc
  @investor_kyc.update_columns(form_type_id: kts_form_type(name, tag).id)
end

When("I open the KYC's edit page with kyc type {string}") do |kyc_type|
  visit edit_investor_kyc_path(@investor_kyc, kyc_type:)
end

def kts_visit_new(form_type, kyc_type)
  # The menu link's own params, then the top-level kyc_type the KYC Type dropdown adds on reload
  visit new_investor_kyc_path('investor_kyc[investor_id]': @investor.id, 'investor_kyc[entity_id]': @entity.id,
                              'investor_kyc[kyc_type]': "Individual", 'investor_kyc[form_type_id]': form_type.id,
                              kyc_type:)
end

When("I open the new KYC page from the {string} form type tagged {string} with kyc type {string}") do |name, tag, kyc_type|
  kts_visit_new(kts_form_type(name, tag), kyc_type)
end

When("I open the new KYC page from the other firm's form type with kyc type {string}") do |kyc_type|
  kts_visit_new(@kts_other_form_type, kyc_type)
end

Then("the KYC should be a {string} on the {string} form type tagged {string}") do |type, name, tag|
  expect(page.status_code).to eq(200)
  kyc = InvestorKyc.find(@investor_kyc.id)
  expect(kyc.type).to eq(type)
  expect(kyc.form_type_id).to eq(kts_form_type(name, tag).id)
end

Then("the KYC should be a {string} with no form type") do |type|
  expect(page.status_code).to eq(200)
  kyc = InvestorKyc.find(@investor_kyc.id)
  expect(kyc.type).to eq(type)
  expect(kyc.form_type_id).to be_nil
end

Then("the KYC type select should show {string}") do |label|
  expect(page).to have_select("kyc_type", selected: label)
end

Then("the new KYC form should be on the {string} form type tagged {string}") do |name, tag|
  expect(page.status_code).to eq(200)
  # The KYC's own hidden field (rendered once per wizard step), not the nested documents' ones
  fields = page.all("input", visible: :all).select { |i| i[:name].to_s.match?(/\A(non_)?individual_kyc\[form_type_id\]\z/) }
  expect(fields.map(&:value).uniq).to eq([kts_form_type(name, tag).id.to_s])
end

Then("the KYC form should show the field {string}") do |label|
  expect(page.html).to include(label)
end

Then("the KYC form should not show the field {string}") do |label|
  expect(page.html).not_to include(label)
end
