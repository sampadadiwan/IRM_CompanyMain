module CommitmentDocsToAppendHelpers
  def create_commitment_doc(name, tag)
    doc = Document.new(name:, owner: @commitment, owner_tag: tag, entity: @entity, user: @user, folder: @commitment.document_folder,
                       file: Rack::Test::UploadedFile.new(Rails.public_path.join("sample_uploads/Offer_1_SPA.pdf"), "application/pdf"))
    doc.save!(validate: false)
  end
end
World(CommitmentDocsToAppendHelpers)

# Steps for features/documents/template_commitment_docs_to_append.feature (H1, H2, E1, X1).

When('I enter the commitment docs {string} and save') do |names|
  find("#document_template_commitment_docs_to_append").fill_in(with: names)
  click_on("Save")
  expect(page).to have_content("successfully")
end

Then('the template\'s commitment docs should be {string}') do |names|
  expect(@document.reload.template_commitment_docs_to_append).to eq(names)
end

Then('the show page should show the commitment docs {string}') do |names|
  expect(page).to have_content(/commitment documents to append/i)
  expect(page).to have_content(names)
end

Given('a commitment has documents {string} tagged {string} and {string} tagged {string}') do |name1, tag1, name2, tag2|
  fund = FactoryBot.create(:fund, entity: @entity)
  investor = FactoryBot.create(:investor, entity: @entity,
                                          investor_entity: FactoryBot.create(:entity, name: "Side Letter LP", entity_type: "Family Office"))
  @commitment = FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor:)
  [[name1, tag1], [name2, tag2]].each { |name, tag| create_commitment_doc(name, tag) }
end

Given('the commitment also has a document {string} tagged {string}') do |name, tag|
  create_commitment_doc(name, tag)
end

When('the template lists the commitment docs {string}') do |names|
  template = Document.new(template_commitment_docs_to_append: names)
  @picked = CapitalCommitmentDocGenerator.allocate.send(:commitment_docs_to_append, @commitment, template)
end

Then('the commitment docs picked should be {string}') do |expected|
  expect(@picked.map { |d| "#{d.name}/#{d.owner_tag}" }.join(", ")).to eq(expected)
end

Then('the commitment docs picked should be {int} documents') do |count|
  expect(@picked.size).to eq(count)
end

# H5: the KYC list goes through the same AppendDocumentPicker
Given('a KYC has documents {string}') do |names|
  investor = FactoryBot.create(:investor, entity: @entity)
  @kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor:)
  names.split(",").map(&:strip).each do |name|
    Document.new(name:, owner: @kyc, entity: @entity, user: @user, folder: @kyc.document_folder,
                 file: Rack::Test::UploadedFile.new(Rails.public_path.join("sample_uploads/Offer_1_SPA.pdf"), "application/pdf")).save!(validate: false)
  end
end

When('the template lists the KYC docs {string}') do |names|
  @picked = AppendDocumentPicker.pick(@kyc.documents, names)
end

Then('the KYC docs picked should be {string}') do |expected|
  expect(@picked.map(&:name).join(", ")).to eq(expected)
end

# H6: the "How names are matched" panel (documents/_append_docs_help) is collapsed until clicked
Then('the wildcard help should be closed') do
  expect(page).to have_css("#append_docs_help_toggle", visible: true)
  expect(page).to have_no_css("#append_docs_help_body", visible: true)
end

When('I open the wildcard help') do
  find("#append_docs_help_toggle").click
end

Then('the wildcard help should explain that one entry can add several documents') do
  within("#append_docs_help_body") do
    expect(page).to have_content("One entry, several documents")
    expect(page).to have_content("alphabetical order")
    expect(page).to have_css("#append_docs_help_examples", text: "Side Letter*:Signed")
  end
end

# H7, E3: docform#appendListsApply shows each list only on templates whose generator reads it
Given('the template is tagged {string} with no append lists') do |tag|
  @document.update_columns(owner_tag: tag, template_docs_to_append: nil, template_commitment_docs_to_append: nil)
end

Given('the template is tagged {string} with the commitment docs {string}') do |tag, names|
  @document.update_columns(owner_tag: tag, template_docs_to_append: nil, template_commitment_docs_to_append: names)
end

Then('the KYC append list should be {word}') do |state|
  expect(page).to have_css("#template_docs_to_append_div", visible: state == "shown" ? :visible : :hidden)
  expect(page).to have_css("#append_docs_help", visible: true) if state == "shown"
end

Then('the commitment append list should be {word}') do |state|
  expect(page).to have_css("#template_commitment_docs_div", visible: state == "shown" ? :visible : :hidden)
end
