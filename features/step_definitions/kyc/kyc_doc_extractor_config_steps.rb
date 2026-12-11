# frozen_string_literal: true

# Step definitions for features/ai/support_agents/kyc_doc_extractor_config.feature
# Tests that extraction_rules JSON structure correctly stores cross-verify and
# freshness settings at the data layer.

# ── Config rule setup ──────────────────────────────────────────────────────

Given('the extractor config has a rule for {string} extracting {string} with cross-verify doc {string} and prompt {string}') do |doc_label, target_field, xv_doc, xv_prompt|
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules << {
    "doc_label" => doc_label,
    "prompt" => "Extract the #{target_field}",
    "target_field" => target_field,
    "cross_verify_doc" => xv_doc,
    "cross_verify_prompt" => xv_prompt
  }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

Given('the extractor config has a rule for {string} extracting {string} with freshness check max {int} months') do |doc_label, target_field, max_age|
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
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

Given('the extractor config has a rule for {string} extracting {string} with cross-verify doc {string} and freshness max {int} months') do |doc_label, target_field, xv_doc, max_age|
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules << {
    "doc_label" => doc_label,
    "prompt" => "Extract the #{target_field}",
    "target_field" => target_field,
    "cross_verify_doc" => xv_doc,
    "cross_verify_prompt" => "Extract the #{target_field} from #{xv_doc}",
    "check_freshness" => true,
    "max_age_months" => max_age
  }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

Given('the extractor config has a rule for {string} extracting {string} without cross-verify or freshness') do |doc_label, target_field|
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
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

# ── Config rule removal ───────────────────────────────────────────────────

When('the rule for target {string} is removed from the config') do |target_field|
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules.reject! { |r| r["target_field"] == target_field }
  @kyc_doc_extractor_agent.update!(
    json_fields: @kyc_doc_extractor_agent.json_fields.merge(
      "extraction_rules" => { form_type_id => rules }
    )
  )
end

# ── Config assertions ─────────────────────────────────────────────────────

Then('the saved extraction rules should have cross_verify_doc {string} for target {string}') do |xv_doc, target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect(rule["cross_verify_doc"]).to eq(xv_doc)
end

Then('the saved extraction rules should have cross_verify_prompt {string} for target {string}') do |xv_prompt, target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect(rule["cross_verify_prompt"]).to eq(xv_prompt)
end

Then('the saved extraction rules should have check_freshness true for target {string}') do |target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect([true, "true"]).to include(rule["check_freshness"])
end

Then('the saved extraction rules should have max_age_months {int} for target {string}') do |max_age, target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect(rule["max_age_months"].to_i).to eq(max_age)
end

Then('the saved extraction rules should not have cross_verify_doc for target {string}') do |target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect(rule["cross_verify_doc"]).to be_blank
end

Then('the saved extraction rules should not have check_freshness for target {string}') do |target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).not_to be_nil, "No rule found for target '#{target_field}'"
  expect(rule["check_freshness"]).to be_blank
end

Then('the saved extraction rules should have no rule for target {string}') do |target_field|
  @kyc_doc_extractor_agent.reload
  rule = find_rule_for_target(target_field)
  expect(rule).to be_nil, "Expected no rule for target '#{target_field}' but found one"
end

# ── Helper ─────────────────────────────────────────────────────────────────

def find_rule_for_target(target_field)
  form_type_id = (@investor_kyc&.form_type_id || 0).to_s
  rules = @kyc_doc_extractor_agent.json_fields.dig("extraction_rules", form_type_id) || []
  rules.find { |r| r["target_field"] == target_field }
end
