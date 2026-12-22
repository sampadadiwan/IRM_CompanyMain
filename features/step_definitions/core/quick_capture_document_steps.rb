# Quick add's Document tab, Quick view's Documents section and the record pages' Documents tabs
# (features/core/quick_capture_documents.feature). Popup helpers: quick_capture_steps.rb.

# ---- Setup ---------------------------------------------------------------------------------------

def qc_subfolder(name, **attrs)
  # The fund's folder is its parent's: a subfolder takes the fund as its owner (Folder#set_parent_permissions)
  folder = @fund.document_folder.children.create!(name:, entity_id: @fund.entity_id)
  folder.update!(**attrs) if attrs.any?
  expect(folder.reload.owner).to eq(@fund)
  folder
end

def qc_document(owner, name, **)
  File.open("public/sample_uploads/CashFlow.xlsx") do |file|
    Document.create!(owner:, name:, entity_id: owner.entity_id, user: @user, file:, **)
  end
end

Given('the fund has the documents subfolder {string}') do |name|
  qc_subfolder(name)
end

Given('the fund has the documents subfolder {string} shared with stakeholders') do |name|
  folder = qc_subfolder(name)
  AccessRight.create!(owner: folder, entity_id: @fund.entity_id, access_to_category: "LP", notify: false)
end

Given('the fund has the private documents subfolder {string} holding {string}') do |name, document_name|
  folder = qc_subfolder(name, private: true)
  qc_document(@fund, document_name, folder:)
end

Given('the fund has the document {string}') do |name|
  qc_document(@fund, name)
end

Given('the fund has the template {string}') do |name|
  qc_document(@fund, name, template: true)
end

Given('the investor has the document {string}') do |name|
  qc_document(@qc_investor, name)
end

Given('the fund has the capital distribution {string}') do |title|
  @qc_distribution = FactoryBot.create(:capital_distribution, fund: @fund, entity: @entity, title:)
end

Given('I have no access to documents') do
  @user.permissions.unset(:enable_documents)
  @user.save!
  expect(User.find(@user.id).enable_documents).to be_falsey
end

# ---- Pages ---------------------------------------------------------------------------------------

When('I open the Documents tab of the capital call') do
  visit capital_call_path(@capital_call)
  click_link "Documents", href: "#docs-tab"
  within("#docs-tab") { expect(page).to have_css("turbo-frame#documents_tree_frame[complete]", wait: 20) }
  qc_mark_page
end

When('I open the Documents tab of the capital distribution') do
  visit capital_distribution_path(@qc_distribution)
  click_link "Documents", href: "#docs-tab"
end

When("I open the investor's own page") do
  visit investor_path(@qc_investor)
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

When('I mark the page') do
  qc_mark_page
end

Then('the Documents tab should be open') do
  within("#docs-tab.active") { expect(page).to have_css("turbo-frame#documents_tree_frame[complete]", wait: 20) }
end

Then('the Documents tab should show {string} without the page reloading') do |name|
  within("#docs-tab") { expect(page).to have_link(name, wait: 20) }
  qc_expect_same_page
end

Then('the Documents tab should be open under {string} listing {string}') do |group, name|
  expect(page).to have_css("#investor_tabs .nav-link.active", text: "#{group} · Documents", wait: 15)
  within("#docs-tab.active") { expect(page).to have_link(name, wait: 20) }
end

Then('I should be on the documents page') do
  expect(page).to have_current_path(documents_path, ignore_query: true, wait: 15)
end

# ---- Popup ---------------------------------------------------------------------------------------

When('I choose the quick document file {string}') do |file_name|
  within(qc_popup) do
    # Uppy's own input, inside the Document tab
    within("#quick_capture_document_form") do
      expect(page).to have_css(".uppy-FileInput-btn", wait: 10)
      attach_file("files[]", File.absolute_path("public/sample_uploads/#{file_name}"), make_visible: true)
      # Uploaded: the file's row shows and the save is allowed again
      expect(page).to have_css("[data-single-upload-target='fileName']", text: file_name, wait: 20)
      expect(page).to have_button("Add document", disabled: false)
    end
  end
end

When('I name the quick document {string}') do |name|
  within(qc_popup) { fill_in "document[name]", with: name }
end

Then('the quick document name should read {string}') do |name|
  within(qc_popup) { expect(page).to have_field("document[name]", with: name) }
end

Then('the quick document folders should offer {string}') do |names|
  within(qc_popup) do
    options = find("#quick_document_folder", wait: 15).all("option").map { |option| option.text.strip }
    expect(options).to eq(names.split(",").map(&:strip))
  end
end

Then('the quick document folders should include {string} but not {string}') do |offered, left_out|
  within(qc_popup) do
    options = find("#quick_document_folder", wait: 15).all("option").map { |option| option.text.strip }
    expect(options).to include(offered)
    expect(options).not_to include(left_out)
  end
end

Then('the quick document tab should have no folder picker') do
  within(qc_popup) do
    expect(page).to have_css("turbo-frame#quick_capture_document_target[complete]", wait: 15)
    expect(page).to have_no_css("#quick_document_folder")
  end
end

When('I pick the quick document folder {string}') do |name|
  within(qc_popup) do
    select_box = find("#quick_document_folder", wait: 15)
    select_box.all("option").find { |option| option.text.strip == name }.select_option
  end
end

Then('the {string} tab should not be offered') do |tab|
  within(qc_popup) { expect(page).to have_no_css("[role=tab]", text: tab) }
end

Then('Quick view should have no Documents section') do
  within(qc_quick_view) do
    expect(page).to have_css("#quick_view_events", wait: 15)
    expect(page).to have_no_css("#quick_view_documents")
  end
end

# What a tampered request would send
When("I point the document at the other firm's fund behind the screen") do
  within(qc_popup) do
    page.execute_script(<<~JS, @group_a_other_fund.id)
      document.querySelector("#quick_capture_document_form input[name='document[owner_id]']").value = arguments[0]
    JS
  end
end

When("I point the document at the other firm's folder behind the screen") do
  folder = @group_a_other_fund.document_folder
  within(qc_popup) do
    find("#quick_document_folder", wait: 15)
    page.execute_script(<<~JS, folder.id)
      const box = document.querySelector("#quick_document_folder")
      box.add(new Option("x", arguments[0], true, true))
    JS
  end
end

# ---- Saved data ----------------------------------------------------------------------------------

Then('the document {string} should be saved on {string} in its main folder') do |name, owner_name|
  document = Document.find_by!(name:)
  expect(document.owner).to eq(qc_record(owner_name))
  expect(document.folder).to eq(document.owner.document_folder)
  expect(document.user).to eq(@user)
  # Quick add never emails, publishes or approves
  expect([document.send_email, document.public_visibility, document.approved]).to eq([false, false, false])
end

Then('the document {string} should be saved in the folder {string}') do |name, folder_name|
  expect(Document.find_by!(name:).folder.name).to eq(folder_name)
end

Then('no document {string} should be saved') do |name|
  expect(Document.where(name:)).to be_empty
end

Then('the full document form should open with the name {string} for the folder {string}') do |name, folder_name|
  expect(page).to have_current_path(new_document_path, ignore_query: true, wait: 15)
  expect(page).to have_field("document[name]", with: name)
  folder = @fund.document_folder.children.find_by!(name: folder_name)
  expect(page).to have_css("input[name='document[folder_id]'][value='#{folder.id}']", visible: :all)
  expect(page).to have_css("input[name='document[owner_id]'][value='#{@fund.id}']", visible: :all)
end

When('I choose the file {string} on the full document form and save') do |file_name|
  path = File.absolute_path("public/sample_uploads/#{file_name}")
  attach_file("files[]", path, make_visible: true)
  wait_for_upload(path)
  click_button "Save", exact: true
  expect(page).to have_text("Document was successfully saved.", wait: 20)
end
