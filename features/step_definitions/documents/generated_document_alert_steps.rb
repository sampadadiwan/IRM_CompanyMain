# The "Document generated" toast (DocumentGeneratedAlert, documents/_generated_alert) and the row it
# puts at the top of an open Documents list (generated_document_controller.js, DocumentsController#list_row)
# - features/documents/doc_gen_live_updates.feature.
#
# The job runs in the test thread while the browser has the page open: the async cable adapter
# (config/cable.yml, test) is in-process, so its broadcasts reach the page Capybara's server served.

# As "we Generate Commitment Agreement for the first capital commitment", without going through the UI
Given("the first capital commitment is ready for document generation") do
  @capital_commitment = CapitalCommitment.last
  @capital_commitment.investor_kyc = InvestorKyc.last
  @capital_commitment.save!
end

# Runs CapitalCommitmentDocJob for @template_name (set by "the fund has a template ...") and keeps
# the document it generated in @generated_doc
def generate_commitment_document
  @capital_commitment ||= CapitalCommitment.last
  template = @capital_commitment.fund.documents.templates.find_by!(name: @template_name)
  CapitalCommitmentDocJob.perform_now(@capital_commitment.fund_id, @capital_commitment.id, @user.id, template_id: template.id)
  @generated_doc = @capital_commitment.documents.not_templates.where(owner_tag: "Generated").order(:id).last
  expect(@generated_doc).to be_present
end

# The page has subscribed to the user's alert stream (turbo-rails marks the source [connected]),
# so a broadcast sent now reaches it
def wait_for_user_alert_stream
  expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all, wait: 15)
end

Given("the commitment's document was generated before the page was opened") do
  generate_commitment_document
  @earlier_doc = @generated_doc
end

When("I open the first capital commitment's page") do
  visit(capital_commitment_path(@capital_commitment))
  # The Documents tab (active on load) carries the owner the toast looks for
  expect(page).to have_css("table#documents[data-documents-owner='CapitalCommitment-#{@capital_commitment.id}']", visible: :all)
end

When("I open the fund's page") do
  visit(fund_path(@capital_commitment.fund))
  expect(page).to have_no_css("table#documents[data-documents-owner='CapitalCommitment-#{@capital_commitment.id}']")
end

When("the commitment's document is generated while the page is open") do
  wait_for_user_alert_stream
  # A marker on the current DOM proves later assertions ran without a page reload
  @page_marker = SecureRandom.hex(4)
  page.execute_script("document.body.dataset.generatedDocMarker = '#{@page_marker}'")
  generate_commitment_document
end

def expect_no_reload
  expect(page.evaluate_script("document.body.dataset.generatedDocMarker")).to eq(@page_marker)
end

Then("the earlier generated document should be listed") do
  expect(page).to have_css("table#documents tr#document_#{@earlier_doc.id}")
end

Then("without reloading, the toast should link to the generated document") do
  within("#user_alert .generated-document-alert", wait: 20) do
    expect(page).to have_text("Document generated:")
    expect(page).to have_link(@generated_doc.name, href: document_path(@generated_doc))
  end
  expect_no_reload
end

Then("without reloading, the generated document should be the first row of the Documents list") do
  expect(page).to have_css("table#documents tbody tr:first-child#document_#{@generated_doc.id}", wait: 20)
  expect_no_reload
end

Then("without reloading, the earlier generated document's row should be gone") do
  expect(Document.exists?(@earlier_doc.id)).to be(false)
  expect(page).to have_no_css("tr#document_#{@earlier_doc.id}")
  expect_no_reload
end

Then("the toast should say the document is at the top of the Documents list") do
  within("#user_alert .generated-document-alert") do
    expect(page).to have_text("It's at the top of the Documents list on this page.")
    click_link("Show me")
  end
  expect(page).to have_css("tr.document-row-new#document_#{@generated_doc.id}")
end

Then("the toast should tell me to click the document's name to open it") do
  within("#user_alert .generated-document-alert") do
    expect(page).to have_text("Click its name to open it.")
    expect(page).to have_no_link("Show me")
  end
end

# The flash CapitalCommitmentsController#generate_documentation leaves after the UI's Generate click
Then("I should see the {string} notice") do |text|
  expect(page).to have_css("#notice", text:, wait: 20)
end

Then("the {string} notice should be gone") do |text|
  expect(page).to have_no_css("#notice", text:)
end

Given("there is a document belonging to another company") do
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  # A Document must belong to a user - the factory sets none
  @other_doc = FactoryBot.create(:document, entity: other, user: FactoryBot.create(:user, entity: other), name: "Other Company Agreement",
                                            folder: Folder.where(entity_id: other.id).first || Folder.first)
end

When("I load that document's list row directly") do
  visit(list_row_document_path(@other_doc))
end

Then("I should not see that document's row") do
  expect(page).to have_no_css("tr#document_#{@other_doc.id}")
  expect(page).to have_no_text(@other_doc.name)
end

# The error toast (entity_mailer/doc_gen_errors with show_btn, via ApplicationJob#send_errors_notification).
# The error text carries markup to prove the sanitizer still escapes it inside the toggle.
When("the commitment's document generation finishes with an error while the page is open") do
  wait_for_user_alert_stream
  @page_marker = SecureRandom.hex(4)
  page.execute_script("document.body.dataset.generatedDocMarker = '#{@page_marker}'")
  @toast_error_text = "Template field missing <b>investor_name</b>"
  errors = [{ document: "Commitment Agreement", error: @toast_error_text }]
  CapitalCommitmentDocJob.new.send(:send_errors_notification,
                                   "CapitalCommitmentDocGenerator Document generation completed with 1 errors. Error email sent with details.",
                                   errors, @user.id, "danger")
end

Then("without reloading, the error toast should say {string}") do |text|
  expect(page).to have_css("#user_alert .alert-danger details.doc-gen-errors", text:, wait: 20)
  expect_no_reload
end

When("I click {string} in the error toast") do |label|
  find("#user_alert details.doc-gen-errors summary", text: label).click
end

Then("the error toast should hide the error details") do
  expect(page).to have_css("#user_alert details.doc-gen-errors:not([open])")
  expect(page).to have_no_text(@toast_error_text)
end

Then("the error toast should show the error details") do
  within("#user_alert details.doc-gen-errors[open]") do
    expect(page).to have_text("Error 1")
    # Escaped by the view, so the markup shows as text rather than bolding anything
    expect(page).to have_text(@toast_error_text)
    expect(page).to have_no_css("b", text: "investor_name")
  end
end
