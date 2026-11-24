# Template document name patterns (GeneratedDocumentName, DocumentGeneratorBase#upload)
# - features/core/generated_document_name.feature.
#
# Expected names are written with the same {tokens} as the pattern; expected_document_name fills
# in the record's own values so the scenarios don't hard-code generated investor names / folios.

def expected_document_name(text, record)
  kyc = record.respond_to?(:investor_kyc) ? record.investor_kyc : nil
  text.gsub("{folio_id}", record.folio_id.to_s)
      .gsub("{investor}", kyc&.full_name.presence || record.investor_name.to_s)
      .gsub("{call_name}") { record.capital_call.name }
      .gsub("{distribution_name}") { record.capital_distribution.title }
end

# "each Investor has an approved Investor Kyc" does not link the KYC to the commitment; do it the
# way "the first capital commitment is ready for document generation" does
def link_kyc_to(record)
  commitment = record.capital_commitment
  return if commitment.investor_kyc.present?

  commitment.investor_kyc = InvestorKyc.where(investor_id: commitment.investor_id).last || InvestorKyc.last
  commitment.save!
  record.reload
end

Given("the entity's documents have a {string} field shown only on templates") do |name|
  form_type = @entity.form_types.find_or_create_by!(name: "Document")
  form_type.form_custom_fields.create!(name:, field_type: "TextField", condition_on: "template",
                                       condition_criteria: "eq", condition_params: "true", condition_state: "show")
end

When("I open the new template form for the fund") do
  visit(fund_path(@fund || Fund.last))
  expect(page).to have_button("Actions", wait: 15)
  click_on("Actions")
  find('#misc_action_menu', wait: 10).hover
  # Same JS click as "the fund has a template ... of type ...": the link's tooltip blocks a real click
  page.execute_script("arguments[0].click()", find_link("New Template", wait: 10).native)
  expect(page).to have_field("document_name", wait: 10)
end

When("I turn on the document's Template toggle") do
  toggle_on("document_template")
end

When("I turn off the document's Template toggle") do
  find("label.ios-toggle:has(#document_template)").click if find("#document_template", visible: :all).checked?
end

Then("the document name pattern field should be hidden") do
  expect(page).to have_css(".fcf.conditional.document_template", visible: :hidden)
end

Then("the document name pattern field should be visible") do
  expect(page).to have_css(".fcf.conditional.document_template", visible: :visible)
end

Then("the document name pattern help should be hidden") do
  expect(page).to have_css("#document_name_pattern_help", visible: :hidden)
end

Then("the document name pattern help should explain how to add the field") do
  within("#document_name_pattern_help") do
    expect(page).to have_content("add a Text field named #{GeneratedDocumentName::PATTERN_FIELD}")
    # The firm has no Document custom form yet, so the link creates one
    expect(page).to have_link("Create the Document custom form and add the field",
                              href: new_form_type_path(form_type: { name: "Document" }))
  end
  expect(page).to have_no_css("#document_name_pattern_tokens")
end

Then("the document name pattern help should list the tokens") do
  within("#document_name_pattern_help") do
    GeneratedDocumentName::TOKEN_HELP.each { |token, _value, _applies| expect(page).to have_content(token) }
  end
  expect(page).to have_no_css("#setup_document_name_pattern")
end

Given("the template {string} has the document name pattern {string}") do |name, pattern|
  template = Document.templates.find_by!(name:)
  template.update!(json_fields: (template.json_fields || {}).merge(GeneratedDocumentName::PATTERN_FIELD => pattern))
end

Given("the fund has a distribution template {string}") do |name|
  @fund ||= Fund.last
  @distribution_template = Document.create!(name:, owner_tag: "Distribution Template", template: true,
                                            owner: @fund, entity_id: @fund.entity_id, user: @user,
                                            file: File.new("public/sample_uploads/#{name}.docx", "r"))
end

When("the commitment's document is generated") do
  generate_commitment_document
end

Then("the generated commitment document should be named {string}") do |text|
  @capital_commitment ||= CapitalCommitment.last
  doc = @capital_commitment.documents.generated.order(:id).last
  expect(doc).to be_present
  expect(doc.name).to eq(expected_document_name(text, @capital_commitment))
end

Then("the generated commitment document should have the default name") do
  doc = @capital_commitment.documents.generated.order(:id).last
  expect(doc.name).to eq("#{@template_name} - #{@capital_commitment}")
end

Then("the commitment should have only one document named {string}") do |text|
  expect(@capital_commitment.documents.where(name: expected_document_name(text, @capital_commitment)).count).to eq(1)
end

When("the call notice is generated for the first remittance") do
  @capital_remittance = CapitalRemittance.order(:id).first
  expect(@capital_remittance).to be_present
  link_kyc_to(@capital_remittance)
  CapitalRemittanceDocGenerator.new(@capital_remittance, @call_template.reload, nil, nil, @user.id)
end

Then("the generated call notice should be named {string}") do |text|
  doc = @capital_remittance.documents.where(from_template_id: @call_template.id).order(:id).last
  expect(doc).to be_present
  expect(doc.name).to eq(expected_document_name(text, @capital_remittance))
end

When("the distribution notice is generated for the first payment") do
  @capital_distribution_payment = CapitalDistributionPayment.order(:id).first
  expect(@capital_distribution_payment).to be_present
  link_kyc_to(@capital_distribution_payment)
  CapitalDistributionPaymentDocGenerator.new(@capital_distribution_payment, @distribution_template.reload, nil, nil, @user.id)
end

Then("the generated distribution notice should be named {string}") do |text|
  doc = @capital_distribution_payment.documents.where(from_template_id: @distribution_template.id).order(:id).last
  expect(doc).to be_present
  expect(doc.name).to eq(expected_document_name(text, @capital_distribution_payment))
end
