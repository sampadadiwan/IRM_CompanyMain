# frozen_string_literal: true

# Step definitions for features/kyc/kyc_advisor_doc_extraction.feature — an investor advisor fills the investor's KYC
# from its documents (doc-first wizard + KycDocExtractorAgent) and sends it to the fund.
# The Send To Fund popups' steps are in kyc_send_to_fund_steps.rb.

# The names the upload fields save their documents under. The agent's rules find a document by this name, so a label
# that differs (e.g. "Upload Tax ID") silently extracts nothing.
ADVISOR_KYC_PAN_DOC     = "Upload PAN / Tax ID"
ADVISOR_KYC_ADDRESS_DOC = "Upload Address Proof"
ADVISOR_KYC_CML_DOC     = "CML"

# What the fake LLM reads off each document: document => { field => value }
ADVISOR_KYC_READINGS = {
  ADVISOR_KYC_PAN_DOC => { "PAN" => "ABCDE1234F", "birth_date" => "1980-04-15" },
  ADVISOR_KYC_ADDRESS_DOC => { "address" => "12 MG Road, Bengaluru 560001" },
  ADVISOR_KYC_CML_DOC => { "bank_name" => "HDFC Bank", "bank_account_number" => "50100123456789", "ifsc_code" => "HDFC0000123" }
}.freeze

# ── Setup ────────────────────────────────────────────────────────────────────

# Extraction, document validation, a cross-check (PAN against the CML) and a freshness rule (address proof), all on
Given("the KYC doc extractor reads, validates and cross-checks the PAN, address and CML documents") do
  # One rule per field the document gives
  rules = ADVISOR_KYC_READINGS.flat_map do |doc_label, fields|
    fields.keys.map { |field| { "doc_label" => doc_label, "prompt" => "Read the #{field}.", "target_field" => field } }
  end
  rules.find { |rule| rule["target_field"] == "PAN" }
       .merge!("cross_verify_doc" => ADVISOR_KYC_CML_DOC, "cross_verify_prompt" => "Read the PAN on this CML.")
  rules.find { |rule| rule["target_field"] == "address" }.merge!("check_freshness" => true, "max_age_months" => 3)

  agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  agent.update!(enabled: true, name: "KYC Doc Extractor", llm_model: "gpt-4o",
                json_fields: { "overwrite_mode" => "blank_only", "validate_documents" => true,
                               "extraction_rules" => { @form_type.id.to_s => rules } })
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

# As after the fund asks for the KYC: only the investor's name is on it. The commitment is what lets an advisor, who
# is given access fund by fund, see the KYC (InvestorKyc.for_investor_advisor)
Given("the investor has a blank KYC for their commitment to the fund") do
  blanks = %i[PAN birth_date address corr_address bank_name bank_branch bank_account_type bank_account_number ifsc_code].index_with(nil)
  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor, form_type: @form_type,
                                                  full_name: @investor.investor_name, submission_status: "link_sent",
                                                  link_sent_at: Time.zone.local(2026, 12, 1, 10), expiry_date: Date.new(2099, 12, 31), **blanks)
  @investor_kyc.save!(validate: false)
  @capital_commitment = FactoryBot.build(:capital_commitment, fund: @fund, entity: @entity, investor: @investor, investor_kyc: @investor_kyc,
                                                              folio_id: "A-101", orig_folio_committed_amount_cents: 2_500_000_00)
  # As the app creates one: the operation works out the committed amount the reports show from the orig_ one above
  expect(CapitalCommitmentCreate.call(capital_commitment: @capital_commitment).success?).to be(true)
end

# Through the commitment's Actions menu: it creates the advisor's grant, fund access and investor access together
Given("the fund admin adds the advisor {string} to the commitment") do |email|
  # The advisor already has a login at their own advisory firm
  firm = FactoryBot.create(:entity, name: "Wealth Desk", entity_type: "Investor Advisor")
  FactoryBot.create(:user, email:, first_name: "Asha", last_name: "Rao", entity: firm)
  step "I go to Add Investor Advisor page for commmitment"
  fill_in("investor_advisor_email", with: email)
  click_on("Save")
  step "Investor Advisor is successfully created"
end

# ── The LLM's answers ────────────────────────────────────────────────────────

Given("the advisor's documents are in order") do
  stub_advisor_kyc_llm(cml_pan: ADVISOR_KYC_READINGS[ADVISOR_KYC_PAN_DOC]["PAN"], address_proof_date: 1.month.ago.to_date)
end

Given("the advisor's documents have a wrong CML showing the PAN {string} and an old address proof") do |pan|
  stub_advisor_kyc_llm(cml_pan: pan, address_proof_date: 2.years.ago.to_date, wrong_docs: [ADVISOR_KYC_CML_DOC])
end

# Answers by prompt (uploads have random storage paths, so not by URL). An unexpected prompt raises, so a new kind of
# call cannot pass unnoticed.
def stub_advisor_kyc_llm(cml_pan:, address_proof_date:, wrong_docs: [])
  fake_chat = double("llm_chat")
  allow(fake_chat).to receive(:ask) do |prompt, **_opts|
    label = prompt[/labeled as "([^"]+)"/, 1]
    if prompt.include?("Compare these two")
      # Only asked when the two values differ
      { match_status: "mismatch", reason: "different numbers" }.to_json
    elsif prompt.include?("certification date")
      # The address proof has the only freshness rule
      address_proof_date.iso8601
    elsif label
      # Is the document what its label says, plus the fields asked for (none when only validating)
      valid = wrong_docs.exclude?(label)
      asked = prompt.scan(/^(\w+): Read the/).flatten
      { document_valid: valid, validation_note: valid ? nil : "this is a bank statement" }
        .merge(ADVISOR_KYC_READINGS.fetch(label).slice(*asked)).to_json
    elsif prompt.include?("Read the PAN on this CML.")
      { PAN: cml_pan }.to_json
    else
      raise "Unexpected LLM prompt: #{prompt}"
    end
  end
  # Class-level stub: visible to the Puma thread that runs the (inline) jobs
  allow(LlmService).to receive(:ruby_llm_chat).and_return(fake_chat)
end

# ── The advisor's journey ────────────────────────────────────────────────────

When("the advisor {string} logs in and switches to {string}") do |email, investor_name|
  step "I log out"
  step %(I log in with email "#{email}")
  visit("/")
  step %(I switch to becoming the advisor for "#{investor_name}")
  # Acting in the investor's company, as an investor: not as the fund's staff
  step "my active entity should be the switched entity"
  expect(@user.entity_id).to eq(@investor.investor_entity_id)
  expect(@user.curr_role).to eq("investor")
end

When("the advisor opens the investor's KYC from the KYC list and presses Edit") do
  visit(investor_kycs_path)
  click_on(@investor_kyc.full_name, match: :first)
  expect(page).to have_current_path(investor_kyc_path(@investor_kyc), ignore_query: true)
  find("#investor_kyc_edit_btn").click
  expect(page).to have_content("Upload KYC Documents")
end

When("the advisor uploads the PAN, address proof and CML and continues to the form") do
  { ADVISOR_KYC_PAN_DOC => "pan_card.pdf", ADVISOR_KYC_ADDRESS_DOC => "address_proof.pdf", ADVISOR_KYC_CML_DOC => "sample_kyc1.pdf" }.each do |label, file|
    field = "#custom_file_#{FormCustomField.to_name(label)}"
    page.attach_file(File.absolute_path("./public/sample_uploads/#{file}")) do
      within(field) { click_on "Choose file" }
    end
    wait_for_upload(file, within: field)
  end
  click_on "Continue to Fill Form →"
end

# The values themselves, not the "Fields pre-filled" banner: that shows when the extraction stored no results
Then("the KYC form is filled with what was read off the documents") do
  ADVISOR_KYC_READINGS.values.reduce(:merge).each do |field, value|
    # Steps 2 and 3 are on the page but hidden; the date's ISO value is in a hidden input beside the one shown
    expect(page).to have_css("[name='individual_kyc[#{field}]']", visible: :all)
    values = all("[name='individual_kyc[#{field}]']", visible: :all).map(&:value)
    expect(values).to include(value), "#{field}: expected #{value.inspect}, the form has #{values.inspect}"
  end
end

# When a document is invalid its values are not written to the form — only valid documents fill it
Then("the KYC form is filled with what was read off the valid documents") do
  valid_readings = ADVISOR_KYC_READINGS.except(ADVISOR_KYC_CML_DOC)
  valid_readings.values.reduce(:merge).each do |field, value|
    expect(page).to have_css("[name='individual_kyc[#{field}]']", visible: :all)
    values = all("[name='individual_kyc[#{field}]']", visible: :all).map(&:value)
    expect(values).to include(value), "#{field}: expected #{value.inspect}, the form has #{values.inspect}"
  end
end

# When the CML is invalid, bank fields are not auto-extracted — the advisor fills them manually
When("the advisor completes the rest of the KYC form including bank details") do
  click_on("Next")
  fill_in("individual_kyc_corr_address", with: "12 MG Road, Bengaluru 560001")
  fill_in("individual_kyc_bank_name", with: "HDFC Bank")
  fill_in("individual_kyc_bank_branch", with: "MG Road")
  fill_in("individual_kyc_bank_account_number", with: "50100123456789")
  fill_in("individual_kyc_ifsc_code", with: "HDFC0000123")
  select("Savings Account", from: "individual_kyc_bank_account_type")
  click_on("Next")
end

# Only what no document gave; everything else stays as it was read
When("the advisor completes the rest of the KYC form") do
  click_on("Next")
  fill_in("individual_kyc_corr_address", with: "12 MG Road, Bengaluru 560001")
  fill_in("individual_kyc_bank_branch", with: "MG Road")
  select("Savings Account", from: "individual_kyc_bank_account_type")
  click_on("Next")
end

# ── Outcomes ─────────────────────────────────────────────────────────────────

Then("the open popup lists:") do |table|
  within(open_popup) { table.raw.flatten.each { |issue| expect(page).to have_content(issue) } }
end

Then("the KYC is saved with what was read off the documents") do
  @investor_kyc.reload
  ADVISOR_KYC_READINGS.values.reduce(:merge).each do |field, value|
    saved = @investor_kyc.public_send(field)
    # birth_date is a datetime column: compare its date
    saved = saved.to_date if saved.acts_like?(:time)
    expect(saved.to_s).to eq(value), "#{field}: expected #{value.inspect}, saved #{saved.inspect}"
  end
  expect(@investor_kyc.documents.pluck(:name)).to include(*ADVISOR_KYC_READINGS.keys)
end

# issues: comma separated, in the order they are listed ("" = none)
Then("the send is recorded for the advisor {string} with the issues {string}") do |email, issues|
  confirmed = @investor_kyc.reload.json_fields.dig("verification", "confirmed")
  expect(confirmed).to include("by_id" => User.find_by!(email:).id, "as" => "investor", "issues" => issues.split(", "))
end

Then("the advisor can no longer edit the KYC") do
  expect(page).to have_no_css("#investor_kyc_edit_btn")
  visit(edit_investor_kyc_path(@investor_kyc))
  expect(page).to have_content("This KYC has already been submitted and cannot be edited.")
end

# After the report's Mismatches badge: the fund sees both values side by side
Then("the Extraction Report's mismatches show the PAN {string} against the CML's {string}") do |form_pan, cml_pan|
  within("#er-mismatch-pane") do
    expect(page).to have_css("strong", text: "PAN", exact_text: true)
    expect(page).to have_content(form_pan)
    expect(page).to have_content(cml_pan)
  end
end

# ── Advisor KYC Status report ────────────────────────────────────────────────

# The dashboard widget shows the report's table (funds/_advisor_kyc_status_table) without the advisor's own columns and
# the KYC's details, ending each row with the advisor's next Action
When("the advisor opens Advisor KYC Status on their dashboard") do
  visit(dashboard_entities_path)
  expect(page).to have_css("#advisor_kyc_status_widget #advisor_kyc_status_table tbody tr")
end

# The report's only row, as | column heading | value |. Every column is listed, in order, so one that is missing,
# extra or out of place fails too. "today" is today's date as the screen shows it
Then("the Advisor KYC Status report has exactly these columns and values:") do |table|
  expected = table.raw.map { |heading, value| [heading, value == "today" ? I18n.l(Time.zone.today) : value] }
  within("#advisor_kyc_status_table") do
    expect(page).to have_css("tbody tr", count: 1)
    # A heading's sort arrows come after its text, on lines of their own
    headings = all("thead th").map { |th| th.text.lines.first.to_s.strip }
    values = all("tbody tr td").map(&:text)
    shown = headings.zip(values)
    # RSpec cuts a list this long short: name the columns that differ
    expect(shown).to eq(expected), "expected but not shown: #{expected - shown}\nshown but not expected: #{shown - expected}\ncolumns: #{headings}"
  end
end
