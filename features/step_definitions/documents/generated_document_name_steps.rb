# Template document name patterns (GeneratedDocumentName, DocumentGeneratorBase#upload)
# - features/documents/generated_document_name.feature.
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
  find('#fund_setup_action_menu', wait: 10).hover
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

# The input sits in the Template section's help panel, not in "Description & custom fields"
PATTERN_INPUT = "#document_properties_#{GeneratedDocumentName::PATTERN_FIELD}".freeze

Then("the document name pattern field should be hidden") do
  expect(page).to have_css(PATTERN_INPUT, visible: :hidden)
  expect(page).to have_no_css(".fcf.conditional.document_template", visible: :all)
end

Then("the document name pattern field should be visible") do
  expect(page).to have_css(PATTERN_INPUT, visible: :visible)
end

Then("the document name pattern help should be hidden") do
  expect(page).to have_css("#document_name_pattern_help", visible: :hidden)
end

Then("the document name pattern help should offer to set up document naming") do
  within("#document_name_pattern_help") do
    expect(page).to have_content("Name the documents generated from this template")
    # The link carries the template's tag / owner type so the panel it swaps in lists the right tokens
    expect(page).to have_link("Set up document naming", href: /#{Regexp.escape(setup_document_name_pattern_form_types_path)}(\?|\z)/)
  end
  expect(page).to have_no_css("#document_name_pattern_tokens")
  expect(page).to have_no_css(PATTERN_INPUT, visible: :all)
end

When("I open the edit form of the template {string}") do |name|
  @template = Document.templates.find_by!(name:)
  visit(edit_document_path(@template))
  expect(page).to have_field("document_name", wait: 10)
  # A marker on the current DOM proves later assertions ran without a page reload
  page.execute_script("document.body.dataset.patternMarker = 'set'")
end

When("I click {string} in the document name pattern help") do |label|
  within("#document_name_pattern_help") { click_on(label) }
end

Then("the firm's Document custom form should have the document name pattern field shown only on templates") do
  form_type = GeneratedDocumentName.form_type_for(@template.entity_id)
  expect(form_type).to be_present
  field = form_type.form_custom_fields.find_by(name: GeneratedDocumentName::PATTERN_FIELD)
  expect(field).to be_present
  expect([field.field_type, field.condition_on, field.condition_criteria, field.condition_params, field.condition_state])
    .to eq(%w[TextField template eq true show])
end

Then("the document name pattern field should appear without a page reload") do
  expect(page).to have_css(PATTERN_INPUT, visible: :visible, wait: 10)
  expect(page).to have_css("#document_name_pattern_tokens")
  expect(page.evaluate_script("document.body.dataset.patternMarker")).to eq("set")
end

Then("I can hide and show the document name pattern tokens") do
  expect(page).to have_css("#document_name_pattern_tokens", visible: :visible) # shown by default
  find("#document_name_pattern_tokens_toggle").click
  expect(page).to have_css("#document_name_pattern_tokens", visible: :hidden)
  expect(page).to have_css("#document_name_pattern_tokens_toggle", text: "Show tokens")
  find("#document_name_pattern_tokens_toggle").click
  expect(page).to have_css("#document_name_pattern_tokens", visible: :visible)
  expect(page).to have_css("#document_name_pattern_tokens_toggle", text: "Hide tokens")
end

When("I enter the document name pattern {string} and save") do |pattern|
  find(PATTERN_INPUT).fill_in(with: pattern)
  click_on("Save")
  expect(page).to have_content("successfully")
end

Then("the template {string} should have the document name pattern {string}") do |name, pattern|
  expect(Document.templates.find_by!(name:).json_fields[GeneratedDocumentName::PATTERN_FIELD]).to eq(pattern)
end

Then("the document name pattern help should list the tokens") do
  within("#document_name_pattern_help") do
    GeneratedDocumentName::TOKEN_HELP.each { |token, _value, _applies| expect(page).to have_content(token) }
  end
  expect(page).to have_no_css("#setup_document_name_pattern")
end

Given("the template {string} has the document name pattern {string}") do |name, pattern|
  # Portfolio report templates are picked by id and need not be flagged template
  template = Document.templates.find_by(name:) || Document.find_by!(name:)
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

# ---- Which tokens each type of document gets (GeneratedDocumentName#token_values + what each generator passes)

# Unsaved records shaped like the owner each generator attaches its document to, with the values that
# generator passes to DocumentGeneratorBase#upload (name_tokens + as_of)
def pattern_owner_for(document_type)
  fund = Fund.new(name: "Alpha Fund")
  kyc = InvestorKyc.new(full_name: "Asha Rao")
  period = { start_date: "2026-01-01", end_date: "2026-03-31", as_of: Date.new(2026, 3, 31) }
  case document_type
  when "commitment agreement" then [CapitalCommitment.new(folio_id: "F-1", fund:, investor_kyc: kyc), {}]
  when "commitment-level statement" then [CapitalCommitment.new(folio_id: "F-1", fund:, investor_kyc: kyc), period]
  when "KYC-level statement" then [kyc, period]
  when "call notice"
    [CapitalRemittance.new(folio_id: "F-1", fund:, investor_kyc: kyc, capital_call: CapitalCall.new(name: "Call 1")), { as_of: Date.new(2026, 2, 1) }]
  when "distribution notice"
    [CapitalDistributionPayment.new(folio_id: "F-1", fund:, investor_kyc: kyc, capital_distribution: CapitalDistribution.new(title: "Dist 1")),
     { as_of: Date.new(2026, 2, 1) }]
  when "fund document for a period" then [fund, period]
  when "fund document without a period" then [fund, {}]
  when "portfolio report" then [Investor.new(investor_name: "Ace Limited"), period]
  else raise "Unknown document type #{document_type}"
  end
end

Then("document name patterns should resolve like this:") do |table|
  template = Document.new(name: "Tpl", template: true)
  table.hashes.each do |row|
    owner, tokens = pattern_owner_for(row["document"])
    template.json_fields = { GeneratedDocumentName::PATTERN_FIELD => row["pattern"] }
    namer = GeneratedDocumentName.new(template, owner, tokens)
    name = namer.resolve
    if row["name"] == "(default name)"
      expect(name).to be_nil, "#{row['document']}: expected #{row['pattern']} to fall back, got #{name.inspect}"
      expect(namer.error).to be_present
    else
      expect(name).to eq(row["name"]), "#{row['document']}: #{row['pattern']} gave #{name.inspect} (#{namer.error})"
    end
  end
end

# ---- Generators that pass their period, and those that keep their own names

When("the fund document is generated from {string} for {string} to {string}") do |name, start_date, end_date|
  @fund ||= Fund.last
  @fund_template = Document.templates.find_by!(name:)
  FundDocGenerator.new(@fund, @fund_template, start_date, end_date, @user.id)
end

Given("the fund has a {string} template {string} from {string}") do |tag, name, file|
  @fund ||= Fund.last
  Document.create!(name:, owner_tag: tag, template: true, owner: @fund, entity_id: @fund.entity_id, user: @user,
                   file: File.new("public/sample_uploads/#{file}", "r"))
end

Then("the fund should have a generated document named {string}") do |name|
  expect(@fund.documents.generated.where(from_template_id: @fund_template.id).pluck(:name)).to eq([name])
end

Then("{string}'s {string} report document should be named {string}") do |company, template_name, name|
  investor = Investor.find_by!(investor_name: company)
  template = Document.find_by!(name: template_name)
  expect(investor.documents.where(from_template_id: template.id).pluck(:name)).to eq([name])
end

# Evergreen notes keep "<template> - <dealing date> - <folio> - <fill id>" even with a pattern on the template:
# the fill id is what stops two orders of one folio replacing each other's document
Then("the {string} documents of the dealing date {string} should keep their built-in names") do |template_name, date|
  template = Document.find_by!(name: template_name)
  docs = []
  eventually(timeout: 20) do
    docs = Document.generated.where(from_template_id: template.id).to_a
    expect(docs).not_to be_empty
  end
  docs.each do |doc|
    expect(doc.name).to match(/\A#{Regexp.escape(template_name)} - #{date} - #{Regexp.escape(doc.owner.folio_id)} - \d+\z/)
  end
end

# ---- The token list on the template form follows the template's type

Given("the fund has a {string} template {string}") do |tag, name|
  @fund ||= Fund.last
  @template = Document.create!(name:, owner_tag: tag, template: true, owner: @fund, entity_id: @fund.entity_id, user: @user,
                               file: File.new("public/sample_uploads/Commitment Agreement Template.docx", "r"))
end

When("I open the edit form of that template") do
  visit(edit_document_path(@template))
  expect(page).to have_field("document_name", wait: 10)
end

Then("the document name pattern tokens should be exactly {string}") do |tokens|
  within("#document_name_pattern_help") do
    shown = all("#document_name_pattern_tokens tbody td:first-child code").map(&:text)
    expect(shown).to eq(tokens.split(",").map(&:strip))
    expect(page).to have_no_css("#document_name_pattern_tokens th", text: "Works on")
  end
end

Then("the document name pattern tokens should list every token with where it works") do
  within("#document_name_pattern_help") do
    shown = all("#document_name_pattern_tokens tbody td:first-child code").map(&:text)
    expect(shown).to eq(GeneratedDocumentName::TOKEN_HELP.map(&:first))
    expect(page).to have_css("#document_name_pattern_tokens th", text: "Works on")
  end
end

Then("the document name pattern help should say the pattern does not apply") do
  within("#document_name_pattern_help") do
    expect(page).to have_css("#document_name_pattern_not_used", text: "keep their built-in names")
  end
  expect(page).to have_no_css(PATTERN_INPUT, visible: :all)
  expect(page).to have_no_link("Set up document naming")
end

# ---- Checked on save, warned once, reloaded with the tag

# Written around Document's validation - a pattern saved before patterns were checked on save
Given("the template {string} has the unchecked document name pattern {string}") do |name, pattern|
  template = Document.templates.find_by!(name:)
  template.update_column(:json_fields, (template.json_fields || {}).merge(GeneratedDocumentName::PATTERN_FIELD => pattern))
end

When("I enter the document name pattern {string} and try to save") do |pattern|
  find(PATTERN_INPUT).fill_in(with: pattern)
  click_on("Save")
end

Then("I should see the document name pattern error {string}") do |error|
  expect(page).to have_css(".alert-danger", text: "Document name pattern: #{error}")
end

Then("the template {string} should have no document name pattern") do |name|
  expect(GeneratedDocumentName.pattern_for(Document.templates.find_by!(name:))).to be_nil
end

# The test cache is a null store, which remembers nothing - give the run a real one so "once" can hold
Given("document generation alerts are recorded") do
  store = ActiveSupport::Cache::MemoryStore.new
  allow(Rails).to receive(:cache).and_return(store)
  @user_alerts = []
  allow(UserAlert).to receive(:new).and_wrap_original do |original, *args, **kwargs|
    @user_alerts << kwargs
    original.call(*args, **kwargs)
  end
end

When("the call notices are generated for the first {int} remittances") do |count|
  @capital_remittances = CapitalRemittance.order(:id).first(count)
  expect(@capital_remittances.size).to eq(count)
  @capital_remittances.each do |remittance|
    link_kyc_to(remittance)
    CapitalRemittanceDocGenerator.new(remittance, @call_template.reload, nil, nil, @user.id)
  end
end

Then("those call notices should have their default names") do
  @capital_remittances.each do |remittance|
    doc = remittance.documents.where(from_template_id: @call_template.id).order(:id).last
    expect(doc.name).to eq("Call Doc - #{remittance.investor_kyc.full_name} - #{remittance.folio_id}")
  end
end

Then("I should have been warned once about the document name pattern") do
  warnings = @user_alerts.select { |alert| alert[:level] == "warning" && alert[:message].to_s.include?("document name pattern") }
  expect(warnings.size).to eq(1), warnings.inspect
end

When("I pick {string} as the document's tag") do |tag|
  select(tag, from: "document_owner_tag")
end

When("I type the document name pattern {string}") do |pattern|
  find(PATTERN_INPUT).fill_in(with: pattern)
end

Then("the document name pattern input should contain {string}") do |pattern|
  expect(find(PATTERN_INPUT).value).to eq(pattern)
end
