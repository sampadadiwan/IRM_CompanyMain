# Steps for features/documents/template_docs_to_append.feature (H1, E1-E3, X1).

module TemplateDocsToAppendHelpers
  def docs_to_append_input
    find("#document_template_docs_to_append")
  end

  # "KYC Document 001, KYC Document 002, ..." cut to exactly `length` characters, ending on a letter
  def docs_to_append_list(length)
    names = (1..200).map { |i| format("KYC Document %03d", i) }.join(", ")
    "#{names[0, length - 1]}X"
  end
end
World(TemplateDocsToAppendHelpers)

Given('the child folder has a template {string} with the Docs to append list {string}') do |name, list|
  @document = create_child_folder_document(name)
  # Tagged as a commitment template: the form shows the append lists only on templates that read them
  @document.update_columns(template: true, owner_tag: "Commitment Template", template_docs_to_append: list.presence)
end

When('I enter a Docs to append list of {int} characters and save') do |length|
  @docs_to_append_list = docs_to_append_list(length)
  docs_to_append_input.fill_in(with: @docs_to_append_list)
  click_on("Save")
  expect(page).to have_content("successfully")
end

When('I clear the Docs to append list and save') do
  docs_to_append_input.fill_in(with: "")
  click_on("Save")
  expect(page).to have_content("successfully")
end

When('the template is saved with a Docs to append list of {int} characters') do |length|
  @docs_to_append_list = docs_to_append_list(length)
  @saved = @document.update(template_docs_to_append: @docs_to_append_list)
end

Then('the template\'s Docs to append list should be the {int}-character list') do |length|
  saved_list = @document.reload.template_docs_to_append
  expect(saved_list.length).to eq(length)
  expect(saved_list).to eq(@docs_to_append_list)
end

Then('the template\'s Docs to append list should be blank') do
  expect(@document.reload.template_docs_to_append).to be_blank
end

Then('the template\'s Docs to append list should still be {string}') do |list|
  expect(@document.reload.template_docs_to_append).to eq(list)
end

Then('the show page should show the whole Docs to append list') do
  expect(page).to have_content(/Documents to Append/i)
  expect(page).to have_content(@docs_to_append_list)
end

Then('the show page should not show a Docs to append list') do
  expect(page).to have_css("#document_header")
  expect(page).to have_no_content(/Documents to Append/i)
end

Then('the Docs to append input should accept at most {int} characters') do |length|
  expect(docs_to_append_input["maxlength"]).to eq(length.to_s)
end

Then('the template should not be saved, with the error {string}') do |message|
  expect(@saved).to be(false)
  expect(@document.errors.full_messages).to include(message)
end
