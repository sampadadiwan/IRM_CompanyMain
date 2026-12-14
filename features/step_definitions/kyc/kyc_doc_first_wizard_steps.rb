# frozen_string_literal: true

# Step definitions for features/kyc/kyc_doc_first_wizard.feature
# Tests the doc-first KYC wizard browser flow: upload docs → extraction → pre-filled edit form,
# both for company_admin (via new KYC) and for investors (via magic link to existing KYC).

# ── Background setup ──────────────────────────────────────────────────────────

# Creates a KycDocExtractorAgent with extraction rules for PAN (from "Upload PAN / Tax ID")
# and address (from "Upload Address Proof"). Two things must match or the agent silently extracts nothing:
#   - doc_label: the name the _file.html.erb partial saves the upload under (the field's label; with the default
#     APP_LOCALE "en" the tax id field is "Upload PAN / Tax ID")
#   - the form type: rules are read for the KYC's own form (IndividualKyc, NonIndividualKyc, or the older shared
#     InvestorKyc), so they are set on every KYC form the entity has
Given('there is a KycDocExtractorAgent with PAN and address extraction rules for the entity') do
  # The older shared form, for a KYC type with no form of its own
  FormType.where(entity: @entity, name: "InvestorKyc").first_or_create!(tag: "InvestorKyc")
  rules = [
    { "doc_label" => "Upload PAN / Tax ID", "target_field" => "PAN",
      "prompt" => "Extract the tax identification number (PAN) from this document." },
    { "doc_label" => "Upload Address Proof", "target_field" => "address",
      "prompt" => "Extract the full postal address from this document." }
  ]
  kyc_form_type_ids = FormType.where(entity: @entity, name: %w[InvestorKyc IndividualKyc NonIndividualKyc]).pluck(:id)

  @doc_extractor_agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  @doc_extractor_agent.assign_attributes(
    enabled:   true,
    name:      "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode"   => "blank_only",
      "extraction_rules" => kyc_form_type_ids.to_h { |id| [id.to_s, rules] }
    }
  )
  @doc_extractor_agent.save!
  # Set the support_agents bitflag so entity.support_agents.kyc_doc_extractor_agent? returns true
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

# ── LLM stub ─────────────────────────────────────────────────────────────────

# Stubs LlmService to answer as the agent asks: JSON with a value for each "field: prompt" line of the prompt
# (anything but JSON is a parse error, and nothing is extracted).
# The stub is applied at the class level and is visible across threads (including
# the Puma server thread that handles the inline job in the test environment).
Given('the LLM will read the PAN {string} and the address {string} from the documents') do |pan, address|
  answers = { "PAN" => pan, "address" => address }
  fake_chat = double("llm_chat")
  allow(fake_chat).to receive(:ask) do |prompt, **_opts|
    answers.slice(*prompt.scan(/^(\w+): /).flatten).to_json
  end
  allow(LlmService).to receive(:ruby_llm_chat).and_return(fake_chat)
end

# The agent fills blank fields only, and the KYC factory fills everything in
Given("the KYC's PAN and address are still blank") do
  @investor_kyc.update_columns(PAN: nil, address: nil)
end

# ── Navigation (company admin) ────────────────────────────────────────────────

When('I visit the new investor KYC page') do
  # No sleep(1): visit returns once the page has loaded and its Stimulus controllers connected
  visit new_investor_kyc_path
end



# ── Investor selection ────────────────────────────────────────────────────────

# The doc-first upload form shows a Select2 investor dropdown when investor_id is not
# pre-set. The new KYC form instantiates IndividualKyc by default, so the select element
# carries the "individual_kyc" prefix (individual_kyc_investor_id).
When('I select {string} as the investor for the KYC') do |investor_name|
  investor = Investor.find_by(investor_name: investor_name) ||
             Investor.where("investor_name ILIKE ?", "%#{investor_name}%").first
  expect(investor).not_to be_nil, "Investor '#{investor_name}' not found"
  select investor.investor_name, from: "individual_kyc_investor_id"
end

# The regular new KYC form for that stakeholder: its Stakeholder select (still changeable) preselected with them,
# and the Investing Entity filled with their name (investor_kycs#new does that for an individual KYC with an investor)
Then('the new KYC form is for the stakeholder {string}') do |investor_name|
  expect(page).to have_select("individual_kyc_investor_id", selected: investor_name, visible: :all)
  expect(page).to have_field("individual_kyc_full_name", with: investor_name)
end

# ── File uploads via Uppy ─────────────────────────────────────────────────────

# Uppy's FileInput plugin renders a "Choose file" button/label inside the container div.
# Capybara's block form of attach_file intercepts the file chooser triggered by the click.
# After attaching, Uppy uploads the file to /upload (Shrine XHR endpoint on the test server)
# and on upload-success re-enables the submit button.
#
# Container div IDs derive from FormCustomField.to_name(field_name):
#   APP_LOCALE "en":    sys_t("investor_kyc.tax_id") = "PAN / Tax ID"
#     "Upload PAN / Tax ID" → upload_pan_tax_id → #custom_file_upload_pan_tax_id
#   APP_LOCALE "en-US": sys_t("investor_kyc.tax_id") = "Tax ID"
#     "Upload Tax ID"       → upload_tax_id     → #custom_file_upload_tax_id
#   "Upload Address Proof" → upload_address_proof → #custom_file_upload_address_proof

When('I upload {string} for the Tax ID document field') do |filename|
  filepath = File.absolute_path("./public/sample_uploads/#{filename}")
  page.attach_file(filepath) do
    within '#custom_file_upload_pan_tax_id' do
      click_on 'Choose file'
    end
  end
  # Wait for Uppy upload-success to re-enable the submit button before continuing.
  expect(page).to have_button('Continue to Fill Form →', disabled: false, wait: 15)
end

When('I upload {string} for the Address Proof document field') do |filename|
  filepath = File.absolute_path("./public/sample_uploads/#{filename}")
  page.attach_file(filepath) do
    within '#custom_file_upload_address_proof' do
      click_on 'Choose file'
    end
  end
  expect(page).to have_button('Continue to Fill Form →', disabled: false, wait: 15)
end

# ── Form submission (company admin) ──────────────────────────────────────────

# Clicks the submit button on the doc-first upload form.
# With the inline job adapter in test env, the extraction job runs synchronously:
#   1. KycDocExtractorJob executes → writes redirect URL to Redis (KycDocExtractorJob.redirect_key)
#   2. Controller redirects to processing_investor_kyc_path
#   3. Processing action consumes the marker → redirects immediately to edit page with doc_first_done=1
# What was extracted is asserted by the steps after it.
When('I submit the doc-first upload form') do
  click_on 'Continue to Fill Form →'
  expect(page).to have_current_path(/doc_first_done=1/, wait: 20)
  @investor_kyc = InvestorKyc.order(:id).last
end

# ── Magic link navigation ─────────────────────────────────────────────────────

# The @investor_kyc instance variable must be set by a prior step
# (e.g. "there is a KYC for the investor with submission_status ...").
# Reuses the signed-link step from investor_kyc_send_workflow_steps.rb.

# ── Investor magic link: form submission ──────────────────────────────────────

# After uploading documents via the magic-link session, clicks the submit button
# on the doc_first_for_edit form (which POSTs to doc_first_upload PATCH route
# with the signed_id, then redirects through processing to the pre-filled edit page).
When('I submit the doc-first upload form via magic link') do
  click_on 'Continue to Fill Form →'
  expect(page).to have_current_path(/doc_first_done=1/, wait: 20)
end

# ── Extraction outcome ────────────────────────────────────────────────────────

# The success banner and the values in the form's own inputs. Not "Fields pre-filled from your documents": the form
# shows that line only when the extraction stored no results.
Then('the KYC form is pre-filled with the PAN {string} and the address {string}') do |pan, address|
  expect(page).to have_content("2 fields extracted successfully.")
  # The address is on step 2: in the page, but hidden
  expect(find("[name$='[PAN]']", visible: :all).value).to eq(pan)
  expect(find("[name$='[address]']", visible: :all).value).to eq(address)
end

# ── Cleanup ───────────────────────────────────────────────────────────────────

After('@doc_wizard_magic_link') do
  Capybara.session_name = :default
  Capybara.reset_sessions!
end

# ── Empty submission ──────────────────────────────────────────────────────────

# Had extraction run, the flow would have ended on the job's redirect URL (edit?doc_first_done=1)
# via the processing page. Landing on a URL without doc_first_done, with no documents saved,
# shows the controller short-circuited before enqueuing KycDocExtractorJob.
Then('no KYC document extraction should have been started') do
  expect(page.current_url).not_to include("doc_first_done")
  expect(page.current_url).not_to include("/processing")
  kyc = @investor_kyc || InvestorKyc.order(:id).last
  expect(kyc.documents.exists?).to be(false)
end
