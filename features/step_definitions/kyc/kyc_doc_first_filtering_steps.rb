# frozen_string_literal: true

# Step definitions for features/kyc/kyc_doc_first_filtering.feature
# Tests that the doc-first upload page filters File-type custom fields to only
# show documents with active extraction rules in the KYC Doc Extractor agent.

# ── Background: create FormType with File-type custom fields ─────────────────

Given('there is a KYC form type {string} for the entity with file custom fields:') do |form_type_name, table|
  @form_type = FormType.where(entity: @entity, name: form_type_name).first_or_create!(
    name: form_type_name,
    tag:  form_type_name
  )

  # Also create a non-File field that some File fields depend on (e.g. power_of_attorney)
  condition_parents = table.hashes.map { |row| row["condition_on"] }.compact.reject(&:empty?).uniq
  condition_parents.each do |parent_name|
    FormCustomField.find_or_create_by!(form_type: @form_type, name: parent_name) do |cf|
      cf.field_type = "SelectBox"
      cf.label = parent_name.humanize.titleize
      cf.meta_data = "Yes,No"
      cf.position = 0
    end
  end

  table.hashes.each_with_index do |row, idx|
    attrs = {
      field_type: "File",
      label: row["label"],
      position: idx + 1
    }
    attrs[:condition_on] = row["condition_on"] if row["condition_on"].present?
    attrs[:condition_params] = row["condition_params"] if row["condition_params"].present?
    attrs[:condition_criteria] = "eq" if row["condition_on"].present?
    attrs[:condition_state] = "show" if row["condition_on"].present?

    FormCustomField.find_or_create_by!(form_type: @form_type, name: FormCustomField.to_name(row["label"])) do |cf|
      cf.assign_attributes(attrs)
    end
  end
end

# ── Agent setup with specific rules ──────────────────────────────────────────

Given('there is a KycDocExtractorAgent with rules for {string} and {string} for the entity') do |doc1, doc2|
  @doc_extractor_agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  @doc_extractor_agent.assign_attributes(
    enabled: true,
    name: "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode" => "blank_only",
      "extraction_rules" => {
        @form_type.id.to_s => [
          { "doc_label" => doc1, "prompt" => "Extract data", "target_field" => "field_1" },
          { "doc_label" => doc2, "prompt" => "Extract data", "target_field" => "field_2" }
        ]
      }
    }
  )
  @doc_extractor_agent.save!
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

Given('there is a KycDocExtractorAgent with rules for {string} and freshness-only for {string} for the entity') do |extraction_doc, freshness_doc|
  @doc_extractor_agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  @doc_extractor_agent.assign_attributes(
    enabled: true,
    name: "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode" => "blank_only",
      "extraction_rules" => {
        @form_type.id.to_s => [
          { "doc_label" => extraction_doc, "prompt" => "Extract data", "target_field" => "field_1" },
          { "doc_label" => freshness_doc, "check_freshness" => true, "max_age_months" => 6 }
        ]
      }
    }
  )
  @doc_extractor_agent.save!
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

Given('there is a KycDocExtractorAgent with freshness-only for {string} for the entity') do |freshness_doc|
  @doc_extractor_agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  @doc_extractor_agent.assign_attributes(
    enabled: true,
    name: "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode" => "blank_only",
      "extraction_rules" => {
        @form_type.id.to_s => [
          { "doc_label" => freshness_doc, "check_freshness" => true, "max_age_months" => 6 }
        ]
      }
    }
  )
  @doc_extractor_agent.save!
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

Given('there is a KycDocExtractorAgent with rules for {string} and an empty entry for {string} for the entity') do |extraction_doc, empty_doc|
  @doc_extractor_agent = @entity.agents.find_or_initialize_by(agent_type: "KycDocExtractorAgent")
  @doc_extractor_agent.assign_attributes(
    enabled: true,
    name: "KYC Doc Extractor",
    llm_model: "gpt-4o",
    json_fields: {
      "overwrite_mode" => "blank_only",
      "extraction_rules" => {
        @form_type.id.to_s => [
          { "doc_label" => extraction_doc, "prompt" => "Extract data", "target_field" => "field_1" },
          { "doc_label" => empty_doc }
        ]
      }
    }
  )
  @doc_extractor_agent.save!
  @entity.support_agents.set(:kyc_doc_extractor_agent)
  @entity.save!
end

# ── Help text on custom field ────────────────────────────────────────────────

Given('the {string} custom field has help_text {string}') do |label, text|
  cf = @form_type.form_custom_fields.find_by!(label: label)
  cf.update!(help_text: text)
end

# ── Assertions for additional documents section ──────────────────────────────

Then('I should see {string} in the additional documents section') do |text|
  within_additional_docs do
    expect(page).to have_content(text)
  end
end

Then('I should not see {string} in the additional documents section') do |text|
  if page.has_css?(".mb-4", text: "Additional Documents")
    within_additional_docs do
      expect(page).not_to have_content(text)
    end
  end
end

# Helper to scope assertions to the Additional Documents section
def within_additional_docs(&block)
  # The additional docs section is a div.mb-4 containing the "ADDITIONAL DOCUMENTS" header
  section = page.all(".mb-4").find { |el| el.has_css?(".text-uppercase", text: /additional documents/i) }
  if section
    within(section, &block)
  else
    # If no section found, yield to page (the assertion will fail naturally)
    yield
  end
end
