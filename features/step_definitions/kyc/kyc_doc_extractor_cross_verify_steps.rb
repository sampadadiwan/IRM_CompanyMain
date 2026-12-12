# frozen_string_literal: true

# Step definitions for:
#   features/ai/support_agents/kyc_doc_extractor_cross_verify.feature
#   features/ai/support_agents/kyc_doc_extractor_reextract.feature
#
# Covers cross-document verification (H1-H5, E1-E4), partial match, multi-doc
# worst-of logic, re-extract robustness, form-save preservation, blank_only
# stub entries, standalone validation, and validation propagation.

# ── Background ──────────────────────────────────────────────────────────────
# "the KYC doc extractor agent is enabled for the entity" — sets overwrite to
# "always" by default; individual scenarios override with the KycDocExtractorAgent
# overwrite_mode step from kyc_doc_extractor_agent_steps.rb.

Given("the KYC doc extractor agent is enabled for the entity") do
  @kyc_doc_extractor_agent = FactoryBot.create(
    :support_agent,
    entity: @entity,
    agent_type: "KycDocExtractorAgent",
    enabled: true,
    name: "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode" => "always",
      "extraction_rules" => {}
    }
  )
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

Given("there is an InvestorKyc record for the investor") do
  @investor_kyc = FactoryBot.create(
    :investor_kyc,
    entity: @entity,
    investor: @investor,
    submission_status: "link_sent"
  )
end

# ── Rule configuration ──────────────────────────────────────────────────────

Given("the extractor has a rule for {string} extracting {string} with cross-verify against {string}") do |doc_label, target_field, xv_doc|
  form_type_id = (@investor_kyc.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules << {
    "doc_label" => doc_label,
    "prompt" => "Extract the #{target_field}",
    "target_field" => target_field,
    "cross_verify_doc" => xv_doc,
    "cross_verify_prompt" => "Extract the #{target_field} from this #{xv_doc}"
  }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

Given("the extractor has a rule for {string} extracting {string} without cross-verify") do |doc_label, target_field|
  form_type_id = (@investor_kyc.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules << {
    "doc_label" => doc_label,
    "prompt" => "Extract the #{target_field}",
    "target_field" => target_field
  }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

# ── Document upload stubs (stubbed LLM approach) ────────────────────────────
# Uses "the KYC has a stubbed document labeled" to avoid conflict with the
# onboarding agent's "the KYC has an uploaded document labeled" step which
# attaches real sample files. These tests stub the LLM entirely.

Given("the KYC has a stubbed document labeled {string}") do |doc_label|
  @uploaded_docs ||= {}
  folder = @entity.folders.first_or_create!(name: "KYC Documents", folder_type: :regular)
  doc = FactoryBot.create(:document, owner: @investor_kyc, name: doc_label,
                                      entity: @entity, user: @user, folder: folder)
  stub_url = "https://example.com/#{doc_label.parameterize}.pdf"
  allow(doc).to receive_message_chain(:file, :url).and_return(stub_url)
  allow(doc).to receive_message_chain(:file, :present?).and_return(true)
  allow(doc).to receive_message_chain(:file, :blank?).and_return(false)
  # The upload's id: the check on Save keeps what it read per file id, so a replaced file is read again
  @stub_file_ids ||= {}
  @stub_file_ids[doc_label] = "#{doc_label.parameterize}-v1"
  allow(doc).to receive_message_chain(:file, :id) { @stub_file_ids[doc_label] }
  @uploaded_docs[doc_label] = doc

  allow(@investor_kyc).to receive(:documents).and_return(@uploaded_docs.values)
end

Given("the KYC does not have a document labeled {string}") do |doc_label|
  @uploaded_docs ||= {}
  @uploaded_docs.delete(doc_label)
  allow(@investor_kyc).to receive(:documents).and_return(@uploaded_docs.values)
end

# ── LLM extraction stubs ───────────────────────────────────────────────────

Given("the LLM will extract {string} for {string} from {string}") do |value, field, doc_label|
  @llm_extraction_stubs ||= {}
  @llm_extraction_stubs[doc_label] ||= {}
  @llm_extraction_stubs[doc_label][field] = value
  setup_llm_chat_stub
end

Given("the LLM will raise an error when extracting from {string}") do |doc_label|
  @llm_error_docs ||= []
  @llm_error_docs << doc_label
  setup_llm_chat_stub
end

Given("the LLM comparison will return {string} with reason {string}") do |status, reason|
  @comparison_stubs ||= {}
  @comparison_stubs["_default"] = { "match_status" => status, "reason" => reason }
  setup_llm_chat_stub
end

Given("the KYC already has extraction results from a previous run") do
  @investor_kyc.json_fields ||= {}
  @investor_kyc.json_fields["extraction_results"] = [
    {
      "target_field" => "PAN",
      "status" => "extracted",
      "primary_value" => "OLDPAN123X",
      "primary_doc" => "PAN Card",
      "extracted_at" => 1.hour.ago.iso8601
    }
  ]
  @investor_kyc.save!(validate: false)
end

# ── Agent config helpers ────────────────────────────────────────────────────

Given("the agent has validate_documents enabled") do
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge("validate_documents" => true)
  )
end

Given("the LLM validation will return invalid for {string} with note {string}") do |doc_label, note|
  @validation_stubs ||= {}
  @validation_stubs[doc_label] = { "document_valid" => false, "validation_note" => note }
  setup_llm_chat_stub
end

# The document was replaced by the right one: a new upload, so a new file id
Given("the LLM validation will return valid for {string}") do |doc_label|
  @validation_stubs&.delete(doc_label)
  @stub_file_ids[doc_label] = @stub_file_ids[doc_label].to_s.sub(/-v(\d+)\z/) { "-v#{Regexp.last_match(1).to_i + 1}" } if @stub_file_ids&.key?(doc_label)
  setup_llm_chat_stub
end

Then("the extraction_results should list {string} as invalid documents") do |doc_labels|
  invalid = @investor_kyc.reload.extraction_results.select { |r| r["document_valid"] == false }.pluck("primary_doc")
  expect(invalid).to match_array(doc_labels.split(", "))
end

# ── Extraction results setup (for form-save tests) ──────────────────────────

Given("the KYC has extraction_results with status {string} for field {string}") do |status, field|
  @investor_kyc.json_fields ||= {}
  @investor_kyc.json_fields["extraction_results"] = [
    {
      "target_field" => field,
      "status" => status,
      "primary_value" => "ABCDE1234F",
      "primary_doc" => "PAN Card",
      "extracted_at" => Time.current.iso8601
    }
  ]
  @investor_kyc.save!(validate: false)
end

# ── Form save simulation ────────────────────────────────────────────────────

When("the fund admin saves the KYC form with updated fields") do
  saved_extraction_results = @investor_kyc.json_fields&.dig("extraction_results")
  current_fields = (@investor_kyc.json_fields || {}).except("extraction_results")
  @investor_kyc.assign_attributes(properties: current_fields)
  @investor_kyc.json_fields["extraction_results"] = saved_extraction_results if saved_extraction_results.present?
  @investor_kyc.save!(validate: false)
end

# ── Trigger extraction ──────────────────────────────────────────────────────

# Upload then Save, as the app does it: the extract run fills the form, the verify run (on Save) checks what
# was saved — validity, cross-verify and freshness (docs/kyc_doc_extractor/extract_before_form_verify_on_save.md)
When("I run the KYC doc extractor agent") do
  @extraction_result = KycDocExtractorAgent.call(support_agent_id: @kyc_doc_extractor_agent.id, target: @investor_kyc)
  # The verify run reads the values the extract run saved; the stubbed documents survive a reload
  @investor_kyc.reload
  @verify_result = KycDocExtractorAgent.call(support_agent_id: @kyc_doc_extractor_agent.id, target: @investor_kyc, mode: :verify)
  @investor_kyc.reload
end

# ── Extraction results assertions ────────────────────────────────────────────

Then("the extraction results for {string} should have status {string}") do |field, status|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'. Available: #{results.map { |r| r['target_field'] }.inspect}"
  expect(entry["status"]).to eq(status), "Expected status '#{status}' for '#{field}' but got '#{entry['status']}'"
end

Then("the extraction results for {string} should have cross_verify_doc {string}") do |field, doc|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["cross_verify_doc"].to_s).to include(doc)
end

Then("the extraction results for {string} should have cross_verify_value {string}") do |field, value|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["cross_verify_value"]).to eq(value)
end

Then("the extraction results for {string} should have primary_value {string}") do |field, value|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["primary_value"]).to eq(value)
end

Then("the extraction results for {string} should have match_reason {string}") do |field, reason|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["match_reason"]).to eq(reason)
end

Then("the extraction results for {string} should have cross_verifications with {int} entries") do |field, count|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  xvs = entry["cross_verifications"] || []
  expect(xvs.size).to eq(count), "Expected #{count} cross_verifications for '#{field}' but got #{xvs.size}: #{xvs.inspect}"
end

Then("the extraction results for {string} cross_verifications should include {string} with status {string}") do |field, doc, status|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  xvs = entry["cross_verifications"] || []
  xv_entry = xvs.find { |x| x["doc"] == doc }
  expect(xv_entry).not_to be_nil, "No cross_verification entry for doc '#{doc}' in '#{field}'. Available: #{xvs.map { |x| x['doc'] }.inspect}"
  expect(xv_entry["status"]).to eq(status)
end

Then("the extraction results for {string} should not have a cross_verify_doc") do |field|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["cross_verify_doc"]).to be_blank
end

Then("the PAN field should still be populated with {string}") do |value|
  @investor_kyc.reload
  actual = @investor_kyc.PAN
  expect(actual.to_s).to eq(value)
end

Then("the extraction results should contain only results from the latest run") do
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  old_entries = results.select { |r| r["primary_value"] == "OLDPAN123X" }
  expect(old_entries).to be_empty, "Old extraction results still present"
end

# ── Re-extract-specific assertions (aliases to avoid duplicate definitions) ──

Then("the extraction_results for {string} should still exist") do |field|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "Expected extraction_results entry for '#{field}' to persist but it was wiped"
end

Then("the extraction_results for {string} should have status {string}") do |field, status|
  step %(the extraction results for "#{field}" should have status "#{status}")
end

Then("the extraction_results should have an entry for {string} with status {string}") do |field, status|
  step %(the extraction results for "#{field}" should have status "#{status}")
end

Then("the extraction_results entry for {string} should have primary_value {string}") do |field, value|
  step %(the extraction results for "#{field}" should have primary_value "#{value}")
end

Then("the extraction_results for {string} should have cross_verify_doc {string}") do |field, doc|
  step %(the extraction results for "#{field}" should have cross_verify_doc "#{doc}")
end

Then("the extraction_results for {string} should have validation_note {string}") do |field, note|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["validation_note"]).to eq(note)
end

Then("the extraction_results for {string} should have cross_verifications with {int} entries") do |field, count|
  step %(the extraction results for "#{field}" should have cross_verifications with #{count} entries)
end

# ── LLM chat stub helper ────────────────────────────────────────────────────
# Builds a single fake LLM chat object that handles extraction, validation,
# and comparison calls based on the stubs registered in the scenario.

def setup_llm_chat_stub
  extraction_stubs = @llm_extraction_stubs || {}
  error_docs = @llm_error_docs || []
  comparison_stubs = @comparison_stubs || {}
  validation_stubs = @validation_stubs || {}
  uploaded_docs = @uploaded_docs || {}
  freshness_date_stubs = @freshness_date_stubs || {}
  freshness_error_docs = @freshness_error_docs || []

  fake_chat = double("llm_chat")
  allow(fake_chat).to receive(:ask) do |prompt, **opts|
    doc_url = opts[:with]&.first.to_s
    matched_doc = uploaded_docs.find { |label, _d| doc_url.include?(label.parameterize) }&.first

    # Freshness date call — prompt asks for issue/certification date
    if prompt.include?("issue date") || prompt.include?("certification date")
      if matched_doc && freshness_error_docs.include?(matched_doc)
        raise StandardError, "LLM freshness error for #{matched_doc}"
      elsif matched_doc && freshness_date_stubs[matched_doc]
        freshness_date_stubs[matched_doc]
      else
        "UNKNOWN"
      end

    # Error stub: raise if this doc is in the error list
    elsif matched_doc && error_docs.include?(matched_doc)
      raise StandardError, "LLM error for #{matched_doc}"

    # LLM comparison call (no file attachment, prompt asks to compare values)
    elsif prompt.include?("Compare these two")
      if comparison_stubs["_default"]
        comparison_stubs["_default"].to_json
      else
        '{"match_status": "mismatch", "reason": "values differ"}'
      end

    # Validation-only call (prompt asks "does it match this label", no extraction fields)
    elsif prompt.include?("does it match this label") && !prompt.match?(/extract the following/i)
      matched_val_doc = validation_stubs.keys.find { |label| prompt.include?(label) }
      if matched_val_doc
        validation_stubs[matched_val_doc].to_json
      else
        '{"document_valid": true, "validation_note": null}'
      end

    # Combined validation + extraction call
    elsif prompt.include?("verify") && prompt.include?("Extract")
      fields = matched_doc ? (extraction_stubs[matched_doc] || {}) : {}
      matched_val_doc = validation_stubs.keys.find { |label| prompt.include?(label) }
      result = if matched_val_doc
                 validation_stubs[matched_val_doc].merge(fields)
               else
                 { "document_valid" => true, "validation_note" => nil }.merge(fields)
               end
      result.to_json

    # Regular extraction call
    elsif matched_doc && extraction_stubs[matched_doc]
      extraction_stubs[matched_doc].to_json

    else
      "{}"
    end
  end

  allow(LlmService).to receive(:ruby_llm_chat).and_return(fake_chat)
end
