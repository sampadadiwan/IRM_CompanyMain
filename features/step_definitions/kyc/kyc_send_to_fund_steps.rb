# frozen_string_literal: true

# Step definitions for features/kyc/kyc_send_to_fund.feature — the KYC doc extractor's check on Submit KYC and
# the Send To Fund popup, driven through the real screens.
# Design: docs/kyc_doc_extractor/extract_before_form_verify_on_save.md

# The extractor is on for the entity (flag + an enabled agent) with one rule: the PAN on the "PAN Card" document,
# cross-verified against the "CML" document. Both documents are uploaded on the KYC (real files, so each has a
# file id the check keys its readings by).
Given("the KYC doc extractor checks the PAN against the CML for the KYC") do
  # The rules are kept per form type: use the KYC's own (or give it one)
  form_type = @investor_kyc.form_type ||
              FormType.create!(entity: @entity, name: @investor_kyc.class.name, tag: @investor_kyc.class.name)
  @investor_kyc.update_column(:form_type_id, form_type.id) if @investor_kyc.form_type_id != form_type.id

  agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  agent.assign_attributes(
    enabled: true, name: "KYC Doc Extractor", llm_model: "gpt-4o",
    json_fields: { "overwrite_mode" => "blank_only", "validate_documents" => true,
                   "extraction_rules" => { form_type.id.to_s => [
                     { "doc_label" => "PAN Card", "prompt" => "Read the PAN.", "target_field" => "PAN",
                       "cross_verify_doc" => "CML", "cross_verify_prompt" => "Read the PAN on this CML." }
                   ] } }
  )
  agent.save!
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!

  folder = @entity.folders.first_or_create!(name: "KYC Documents", folder_type: :regular)
  ["PAN Card", "CML"].each do |label|
    FactoryBot.create(:document, owner: @investor_kyc, name: label, entity: @entity, folder:, user: @user)
  end
end

# The LLM's answers for the check, routed by prompt (real uploads have random storage paths, so not by URL):
# every document matches its label, documents carry no date, and the CML shows the given PAN — "the saved one"
# reads the KYC's PAN at the moment of the check, i.e. what the investor submitted.
Given("the CML shows the PAN saved on the KYC") do
  stub_kyc_check_llm(cml_pan: :saved)
end

Given("the CML shows the PAN {string}") do |pan|
  stub_kyc_check_llm(cml_pan: pan)
end

# E8 — the call that compares the two PANs fails (a timeout); the documents themselves are read fine
Given("the CML shows the PAN {string} but the comparison call fails") do |pan|
  stub_kyc_check_llm(cml_pan: pan, compare_fails: true)
end

# E18 / E19 — somebody else saves the KYC after the check's job loaded it: done from inside its first AI call
Given("the KYC's PAN and a custom field change while the check runs") do
  kyc_id = @investor_kyc.id
  @during_kyc_check = lambda do
    kyc = InvestorKyc.find(kyc_id)
    kyc.update_columns(PAN: "NEWPA1234N", json_fields: kyc.json_fields.merge("occupation_note" => "Doctor"))
  end
end

def stub_kyc_check_llm(cml_pan:, compare_fails: false)
  kyc_id = @investor_kyc.id
  @kyc_check_llm_calls = 0
  fake_chat = double("llm_chat")
  allow(fake_chat).to receive(:ask) do |prompt, **_opts|
    @kyc_check_llm_calls += 1
    # Once only: the change another user makes while the check is under way
    during = @during_kyc_check
    @during_kyc_check = nil
    during&.call
    if prompt.include?("Compare these two")
      raise "LLM timeout" if compare_fails

      '{"match_status": "mismatch", "reason": "different numbers"}'
    elsif prompt.include?("does it match this label")
      '{"document_valid": true, "validation_note": null}'
    elsif prompt.include?("issue date") || prompt.include?("certification date")
      "UNKNOWN"
    else
      # A cross-verify read: answer the PAN, nothing else
      pan = cml_pan == :saved ? InvestorKyc.find(kyc_id).PAN : cml_pan
      prompt.scan(/^(\w+):/).flatten.index_with { |field| field == "PAN" ? pan : "" }.to_json
    end
  end
  # Class-level stub: visible to the Puma thread that runs the (inline) check job
  allow(LlmService).to receive(:ruby_llm_chat).and_return(fake_chat)
end

# ── Screens ──────────────────────────────────────────────────────────────────

# The popup that opened by itself (or by a click), by its title
Then("the {string} popup is open") do |title|
  expect(page).to have_css(".modal.show .modal-title", text: title, wait: 10)
end

Then("no popup is open") do
  expect(page).to have_no_css(".modal.show")
end

# The popup on top. While Bootstrap swaps one popup for another ("Send anyway…") both briefly carry .show, and
# a button such as "Re-open KYC" is on the page as well as in its popup — so steps act inside the last one
def open_popup
  expect(page).to have_css(".modal.show", wait: 10)
  all(".modal.show").last
end

When("I tick the send confirmation") do
  within(open_popup) { check("send_to_fund_confirm") }
end

When("I type {string} in the send confirmation") do |word|
  within(open_popup) { fill_in("send_to_fund_typed", with: word) }
end

Then("the popup's {string} button is disabled") do |label|
  within(open_popup) { expect(page).to have_button(label, disabled: true) }
end

When("I press {string} in the open popup") do |label|
  within(open_popup) { click_on(label) }
end

# The bar's own button, once no popup is fading out over it
When("I open the send popup from the document check bar") do
  expect(page).to have_no_css(".modal-backdrop")
  find("#kyc_send_to_fund_btn:not([disabled])").click
end

# What a hand-made request does: send the popup's form although the page keeps its button disabled
When("I force the send popup's Send button") do
  popup = open_popup
  page.execute_script("document.getElementById('send_to_fund_submit').disabled = false")
  within(popup) { find("#send_to_fund_submit").click }
end

# Waits for the next page: the old one's bar still offers Check again, the new one's (a sent KYC) does not
When("I press Check again and the page answers") do
  find("#kyc_verification_check_again_btn").click
  expect(page).to have_no_css("#kyc_verification_check_again_btn", wait: 10)
end

Then("the Extraction Report tab lists the earlier send with {string}") do |issue|
  click_tab("Extraction Report")
  within("#kyc_sends") do
    expect(page).to have_content(issue)
    expect(page).to have_content("Earlier — opened again since")
  end
end

# VD-1 — the bar's link to the issues in full (fund staff)
When("I press View details on the document check bar") do
  find("#kyc_verification_details_btn").click
end

Then("the Extraction Report tab is open and shows the CML's PAN {string}") do |pan|
  expect(page).to have_css("#extraction-report-tab.active", wait: 10)
  expect(page).to have_current_path(/tab=extraction-report-tab/)
  within("#extraction-report-tab") { expect(page).to have_content(pan) }
end

Then("the document check bar says {string}") do |text|
  expect(page).to have_css("#kyc_verification_bar", text:, wait: 10)
end

Then("the Send To Fund button is disabled with the reason {string}") do |reason|
  expect(page).to have_css("#kyc_send_to_fund_btn[disabled]")
  # Bootstrap moves title into data-bs-original-title once the tooltip is set up
  holder = find("#kyc_send_to_fund_blocked [data-bs-toggle='tooltip']", visible: :all)
  expect(holder["data-bs-original-title"].presence || holder["title"]).to include(reason)
end

Then("the KYC form has no confirmation tick") do
  expect(page).to have_no_field("I confirm all details provided are complete to the best of my knowledge.")
  expect(page).to have_no_css("##{@investor_kyc.type_from_kyc_type.underscore}_completed_by_investor", visible: :all)
end

# ── Stored state ─────────────────────────────────────────────────────────────

Then("the KYC's send is recorded with the acknowledged issue {string}") do |issue|
  confirmed = @investor_kyc.reload.json_fields.dig("verification", "confirmed")
  expect(confirmed).to be_present, "No confirmation stored: #{@investor_kyc.json_fields['verification'].inspect}"
  expect(confirmed["issues"]).to eq([issue])
  expect(confirmed["as"]).to eq("investor")
end

Then("the KYC's send is recorded with no acknowledged issues") do
  confirmed = @investor_kyc.reload.json_fields.dig("verification", "confirmed")
  expect(confirmed).to be_present
  expect(confirmed["issues"]).to eq([])
end

Then("the document check found no mismatch") do
  expect(page).to have_no_content("Mismatch")
  statuses = @investor_kyc.reload.extraction_results.pluck("status")
  expect(statuses).not_to include("mismatch")
end

Then("the custom field saved while the check ran is kept") do
  expect(@investor_kyc.reload.json_fields["occupation_note"]).to eq("Doctor")
end

Given("a document check started 6 minutes ago and never finished") do
  KycVerificationStore.merge_verification(@investor_kyc, { "state" => "running", "run_id" => "dead", "started_at" => 6.minutes.ago.iso8601 })
end

Then("the KYC's documents were not checked") do
  verification = @investor_kyc.reload.json_fields&.dig("verification") || {}
  expect(verification["state"]).not_to eq("checked")
  expect(@kyc_check_llm_calls.to_i).to eq(0)
end

Then("the earlier send is kept in the KYC's history") do
  verification = @investor_kyc.reload.json_fields["verification"]
  expect(verification["confirmed"]).to be_nil
  expect(Array(verification["history"]).size).to eq(1)
end

# A KYC that was sent through Send To Fund earlier (the stored confirmation the Re-open must archive)
Given("the KYC was sent to the fund through Send To Fund") do
  @investor_kyc.update_columns(submission_status: "completed", completed_by_investor: true, submitted_at: Time.current)
  confirmation = { "at" => Time.current.iso8601, "by" => "Meera", "as" => "investor", "check_state" => "issues", "issues" => ["Mismatch: PAN"] }
  KycVerificationStore.merge_verification(@investor_kyc, { "confirmed" => confirmation })
end

When("I open the KYC edit page as the fund admin") do
  visit(edit_investor_kyc_path(@investor_kyc))
end

# In the session the Background logged the fund admin into (not the magic-link one)
When("I open the KYC page as the fund admin") do
  visit(investor_kyc_path(@investor_kyc))
end
