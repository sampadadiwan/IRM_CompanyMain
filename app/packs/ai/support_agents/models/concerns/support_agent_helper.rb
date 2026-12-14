module SupportAgentHelper
  extend ActiveSupport::Concern

  # Performs consistency checks between expected model attribute values
  # and values automatically extracted from associated documents by the LLM.
  #
  # @param ctx [Hash] execution context containing :llm (the language model instance)
  #                   and :issues (collection of issues found during checks)
  # @param model [ActiveRecord::Base] the record whose attributes are validated
  # @return [void]
  def check_field_to_document_consistency(ctx, model)
    mappings = parse_field_document_mappings
    Rails.logger.debug { "[SupportAgent] Parsed field-document mappings: #{mappings.inspect}" }

    llm = ctx[:llm]
    return if mappings.blank?

    # For each mapping between documents and model fields,
    # locate the document and extract its values for comparison.
    mappings.each do |doc_name, field_map|
      doc = model.documents.find { |d| d.name.downcase == doc_name.downcase }
      next if doc.nil?

      Rails.logger.debug { "[SupportAgent] Starting field-to-document consistency check for #{doc.name} (#{field_map.keys.join(', ')}) #{model.class.name} ID=#{model.id}" }

      extracted = extract_fields_from_document(ctx, llm, doc, field_map)
      Rails.logger.debug { "Extracted fields from document #{doc.name}: #{extracted.inspect}" }
      next unless extracted

      invalid_count = compare_extracted_with_model(ctx, doc, model, extracted, field_map)
      ctx[:issues][:document_issues] << { type: :info, name: doc.name, message: "All fields match for #{doc.name}", severity: :success, step: :consistency } if invalid_count.zero?
    end
  end

  # Builds a mapping of model field names to document extraction prompts.
  # Supports two config formats:
  #   1. New structured JSON in json_fields["doc_verification_rules"] (from setup table UI)
  #   2. Old text format on FormCustomField records with meta_data = 'doc_extraction'
  # New format is checked first; falls back to old format for backward compatibility.
  #
  #     {
  #       "Document Label" => { "target_field" => "extraction_prompt", ... }
  #     }
  #
  # @return [Hash{String => Hash{String => String}}]
  def parse_field_document_mappings
    # New structured format from the setup table UI takes precedence
    rules = json_fields["doc_verification_rules"]
    return parse_new_format_mappings(rules) if rules.is_a?(Hash) && rules.values.any? { |v| v.is_a?(Array) && v.present? }

    # Fall back to old text-based format (FormCustomField meta_data = 'doc_extraction')
    doc_extraction_fields = form_custom_fields.where(meta_data: 'doc_extraction')
    document_field_map = {}

    doc_extraction_fields.each do |field|
      Rails.logger.debug { "[SupportAgent] Document extraction field: #{field.name}" }
      field_mappings = json_fields[field.name]
      next if field.name.blank? || field_mappings.blank?

      # Each extraction mapping is stored as a semicolon-separated list of "json_key=prompt"
      document_field_map[field.label] = field_mappings.split(";").to_h { |f| f.split("=") }
    end

    document_field_map
  end

  private

  # Parses the new structured JSON format from the setup table UI.
  # Reads json_fields["doc_verification_rules"] keyed by form_type_id,
  # merges all form types into one flat hash matching the old format shape.
  # Skips rules with blank doc_label or target_field.
  #
  # @param rules [Hash] the doc_verification_rules hash keyed by form_type_id
  # @return [Hash{String => Hash{String => String}}] same shape as old format:
  #   { "Upload PAN" => { "PAN" => "PAN / Tax ID number" } }
  def parse_new_format_mappings(rules)
    document_field_map = {}

    rules.each_value do |entries|
      next unless entries.is_a?(Array)

      entries.each do |entry|
        doc_label    = entry["doc_label"].to_s.strip
        prompt       = entry["prompt"].to_s.strip
        target_field = entry["target_field"].to_s.strip
        next if doc_label.blank? || target_field.blank?

        document_field_map[doc_label] ||= {}
        document_field_map[doc_label][target_field] = prompt.presence || target_field.humanize
      end
    end

    document_field_map
  end

  # Extracts specific fields from a given document using the LLM.
  # Builds a JSON prompt based on defined field mappings and attempts to parse
  # the LLM response. Handles errors gracefully and records issues when parsing fails.
  #
  # @param ctx [Hash] the context object containing logging and issues arrays
  # @param llm [RubyLLM::Client] the language model instance to contact
  # @param doc [Document] the document from which fields should be extracted
  # @param field_map [Hash] mapping of JSON keys to extraction instructions
  # @return [Hash, nil] parsed JSON of extracted field values, or nil on failure
  def extract_fields_from_document(ctx, llm, doc, field_map)
    # Build a prompt instructing the LLM to extract exact fields from the document.
    prompt = <<~PROMPT
      Extract the following fields from the document:
      #{field_map.map { |json_key, extraction_prompt| "#{json_key}: #{extraction_prompt}" }.join("\n")}

      Reply strictly in JSON with the format:
      {"field1": "value1", "field2": "value2", ...}
    PROMPT

    # Send prompt along with the document URL
    file_url = doc.file.url
    Rails.logger.info { "[SupportAgent][FieldConsistency] Sending to LLM — doc=#{doc.name}, file_url=#{file_url}" }
    Rails.logger.info { "[SupportAgent][FieldConsistency] Prompt:\n#{prompt}" }

    raw = llm.ask(prompt, with: [file_url])

    # Clean and normalize the LLM response
    content = if raw.is_a?(RubyLLM::Message)
                raw.content
              else
                raw.to_s
              end

    Rails.logger.info { "[SupportAgent][FieldConsistency] LLM response for #{doc.name}: #{content}" }

    # Strip potential ```json fences from content
    if content.is_a?(String)
      content = content.strip
      content = content.sub(/\A```(?:json)?/i, "").sub(/```$/, "").strip
    end
    JSON.parse(content)
  rescue JSON::ParserError
    # Record issue if LLM output cannot be parsed. Keep the reply's text, not the RubyLLM::Message:
    # that object's to_json recurses without end, so saving the report raised SystemStackError
    ctx[:issues][:document_issues] << { type: :error, message: "Error extracting data from #{doc.name}", severity: :warning,
                                        raw: content.to_s.truncate(500) }
    Rails.logger.warn("[SupportAgent] LLM parse error for document #{doc.name}, raw=#{raw.inspect}")
    nil
  end

  # Compares values extracted from the document with existing model attributes.
  # Logs matches/mismatches and appends blocking issues when discrepancies are detected.
  #
  # @param ctx [Hash] execution context with :issues hash
  # @param doc [Document] the source document
  # @param model [ActiveRecord::Base] the record being validated
  # @param extracted [Hash{String => String}] field values extracted by the LLM
  # @param field_map [Hash] mapping of model attributes to extraction prompts
  # @return [void]
  def compare_extracted_with_model(ctx, doc, model, extracted, field_map)
    invalid_count = 0

    field_map.each_key do |attribute_name|
      extracted_val = extracted[attribute_name]
      # DB column first; fall back to json_fields for custom form fields
      model_val = model[attribute_name] || model.try(:json_fields)&.dig(attribute_name)

      Rails.logger.info { "[SupportAgent][FieldConsistency] Comparing #{attribute_name} — extracted=#{extracted_val.inspect}, form_value=#{model_val.inspect}" }

      # Perform type-specific comparisons to reduce false mismatches.
      matched = if extracted_val.nil?
                  false
                else
                  case model_val
                  when String
                    extracted_val.to_s.gsub(/\s+/, "").casecmp?(model_val.gsub(/\s+/, ""))
                  when Date, Time, DateTime, ActiveSupport::TimeWithZone
                    begin
                      Date.local_parse(extracted_val.to_s) == model_val.to_date
                    rescue ArgumentError, TypeError
                      false
                    end
                  when Numeric, Integer, Float, BigDecimal
                    extracted_val.to_d == model_val.to_d
                  else
                    extracted_val.to_s == model_val.to_s
                  end
                end

      if matched
        Rails.logger.debug { "[SupportAgent] Field matched: #{doc.name} matches #{attribute_name}" }
      else
        invalid_count += 1
        # Record mismatch issue for later reporting/handling
        ctx[:issues][:document_issues] << {
          type: :field_mismatch,
          name: doc.name,
          severity: :blocking,
          step: :consistency,
          message: "#{doc.name}, #{attribute_name} (#{extracted_val}) does not match #{model.class.name} (#{model_val})"
        }
        Rails.logger.debug { "[SupportAgent] Field mismatch in #{doc.name}: #{attribute_name}=#{extracted_val.inspect}, expected #{attribute_name}=#{model_val.inspect}" }
      end
    end

    invalid_count
  end
end
