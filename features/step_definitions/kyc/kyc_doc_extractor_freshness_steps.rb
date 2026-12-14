# frozen_string_literal: true

# Step definitions for features/ai/support_agents/kyc_doc_extractor_freshness.feature
# Tests document age checking: fresh/stale/unknown status, upload date fallback,
# strictest max_age deduplication, and error handling.

# ── Freshness rule configuration ───────────────────────────────────────────

Given('the extractor has a rule for {string} extracting {string} with freshness check max {int} months') do |doc_label, target_field, max_age|
  form_type_id = (@investor_kyc.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules << {
    "doc_label" => doc_label,
    "prompt" => "Extract the #{target_field}",
    "target_field" => target_field,
    "check_freshness" => true,
    "max_age_months" => max_age
  }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

Given('the extractor has a rule for {string} extracting {string} without freshness check') do |doc_label, target_field|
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

# ── Document upload stubs with timestamps ─────────────────────────────────

Given('the KYC has a stubbed document labeled {string} uploaded recently') do |doc_label|
  @uploaded_docs ||= {}
  folder = @entity.folders.first_or_create!(name: "KYC Documents", folder_type: :regular)
  doc = FactoryBot.create(:document, owner: @investor_kyc, name: doc_label,
                                      entity: @entity, user: @user, folder: folder,
                                      created_at: 1.month.ago)
  stub_url = "https://example.com/#{doc_label.parameterize}.pdf"
  allow(doc).to receive_message_chain(:file, :url).and_return(stub_url)
  allow(doc).to receive_message_chain(:file, :present?).and_return(true)
  allow(doc).to receive_message_chain(:file, :blank?).and_return(false)
  # The upload's id: the check on Save keeps the document's date per file id
  @stub_file_ids ||= {}
  @stub_file_ids[doc_label] = "#{doc_label.parameterize}-v1"
  allow(doc).to receive_message_chain(:file, :id) { @stub_file_ids[doc_label] }
  @uploaded_docs[doc_label] = doc

  allow(@investor_kyc).to receive(:documents).and_return(@uploaded_docs.values)
end

# ── LLM freshness date stubs ─────────────────────────────────────────────

Given('the LLM will return a recent date for the document {string}') do |doc_label|
  @freshness_date_stubs ||= {}
  @freshness_date_stubs[doc_label] = 2.months.ago.to_date.to_s
  setup_llm_chat_stub
end

Given('the LLM will return an old date for the document {string}') do |doc_label|
  @freshness_date_stubs ||= {}
  @freshness_date_stubs[doc_label] = 10.months.ago.to_date.to_s
  setup_llm_chat_stub
end

Given('the LLM will return {string} for the date of document {string}') do |date_response, doc_label|
  @freshness_date_stubs ||= {}
  @freshness_date_stubs[doc_label] = date_response
  setup_llm_chat_stub
end

Given('the LLM will raise an error for freshness date of {string}') do |doc_label|
  @freshness_error_docs ||= []
  @freshness_error_docs << doc_label
  setup_llm_chat_stub
end

# ── Freshness result assertions ──────────────────────────────────────────

Then('the extraction results for {string} should have freshness_status {string}') do |field, status|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'. Available: #{results.map { |r| r['target_field'] }.inspect}"
  expect(entry["freshness_status"]).to eq(status), "Expected freshness_status '#{status}' for '#{field}' but got '#{entry['freshness_status']}'"
end

Then('the extraction results for {string} should have document_age_months greater than {int}') do |field, months|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["document_age_months"].to_i).to be > months
end

Then('both extraction results for {string} should use max_age_months {int}') do |doc_label, max_age|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  doc_entries = results.select { |r| r["primary_doc"] == doc_label }
  expect(doc_entries).not_to be_empty, "No extraction_results entries for doc '#{doc_label}'"
  doc_entries.each do |entry|
    next unless entry["max_age_months"]

    expect(entry["max_age_months"].to_i).to eq(max_age),
      "Expected max_age_months #{max_age} for '#{entry['target_field']}' but got #{entry['max_age_months']}"
  end
end

Then('the extraction results for {string} should have freshness_note mentioning {string}') do |field, text|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  expect(entry).not_to be_nil, "No extraction_results entry for '#{field}'"
  expect(entry["freshness_note"].to_s.downcase).to include(text.downcase),
    "Expected freshness_note to mention '#{text}' but got '#{entry['freshness_note']}'"
end

Then('the extraction results for {string} should not have freshness_status') do |field|
  @investor_kyc.reload
  results = @investor_kyc.json_fields&.dig("extraction_results") || []
  entry = results.find { |r| r["target_field"] == field }
  if entry
    expect(entry["freshness_status"]).to be_blank,
      "Expected no freshness_status for '#{field}' but got '#{entry['freshness_status']}'"
  end
end
