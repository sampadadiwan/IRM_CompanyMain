# frozen_string_literal: true

# KycDocExtractorAgent — document-first KYC wizard support agent.
#
# Reads extraction_rules from json_fields, keyed by form_type_id, and for each rule
# sends the matching uploaded document to the LLM with the configured prompt.
# Extracted values are written back to the InvestorKyc record:
#   - As a DB column attribute if InvestorKyc.column_names includes the target_field
#   - Otherwise as json_fields[target_field]
#
# After primary extraction, three optional post-processing steps run:
#   0. Document validation — if validate_documents is enabled, the extraction prompt
#      is augmented to also verify the document matches its label. Combined into the
#      same LLM call as extraction (zero additional calls).
#   1. Cross-document verification — extracts the same field from a second document
#      and compares values. Configured per-rule via cross_verify_doc + cross_verify_prompt.
#   2. Document freshness check — asks the LLM for the document date and flags docs
#      older than max_age_months. Configured per-rule via check_freshness + max_age_months.
#
# Results from all four steps are merged and stored in
# investor_kyc.json_fields["extraction_results"] for the form UI to render inline indicators.
#
# Overwrite behaviour is controlled by json_fields["overwrite_mode"]:
#   "blank_only" (default) — only write if the current field value is blank
#   "always"               — overwrite regardless of existing value
#
# Configuration in SupportAgent.json_fields:
#   {
#     "overwrite_mode": "blank_only",
#     "validate_documents": false,
#     "extraction_rules": {
#       "FORM_TYPE_ID": [
#         {
#           "doc_label": "PAN Card",
#           "prompt": "Extract the PAN number",
#           "target_field": "PAN",
#           "cross_verify_doc": "CML",
#           "cross_verify_prompt": "Extract the PAN number from this CML",
#           "check_freshness": true,
#           "max_age_months": 6
#         }
#       ]
#     }
#   }
class KycDocExtractorAgent < SupportAgentService
  DESCRIPTION = "Extracts field values from uploaded KYC documents and pre-populates the form."

  # value_source of a stored result: where its primary_value came from
  VALUE_READ = "document"    # this agent read it from the document and wrote it on the form
  VALUE_ON_FORM = "form"     # it was on the form already, so the agent left it alone

  # Result statuses that are a cross-verify verdict (cleared when a verify run gives the field none)
  XV_STATUSES = %w[verified partial_match mismatch].freeze

  # The reason llm_compare_values gives when its own call failed (never cached)
  COMPARE_FAILED = "Could not determine match level"

  # Answers a model gives when it could not find or read a value. Anchored, so a real value that
  # merely contains one of these words (e.g. an address with "None" in it) is still written.
  NOT_FOUND_ANSWER = %r{\A(n/?a|null|nil|none|unknown|not\s+(visible|found|available|provided|applicable|legible|readable)|-+)\.?\z}i

  LONG_DESCRIPTION = <<~DESC
    Document-first KYC wizard agent. When an investor uploads documents before filling the form,
    this agent reads each document with the configured extraction rules, asks the LLM to extract
    specific field values, and writes them back into the InvestorKyc record so the form is
    pre-populated for the investor to review and complete.

    After extraction, the agent can optionally:
    • Cross-verify extracted values against a second document (e.g. PAN from PAN Card vs CML)
    • Check document freshness (reject documents older than a configurable age limit)

    Results — including verification status and freshness — are stored in the InvestorKyc record
    so the KYC form can display inline indicators (verified/mismatch/warning) next to each field.

    Configuration per form_type defines which document label to read, what prompt to send, and
    which field (DB column or json_field) to write the result into.
    Overwrite mode: "blank_only" (default) or "always".
  DESC

  step :initialize_agent
  step :extract_and_populate

  # Extraction operates on a single InvestorKyc record.
  def targets(entity_id)
    InvestorKyc.where(entity_id: entity_id)
  end

  # Setup health check. With no extraction_rules the agent "succeeds" while
  # extracting nothing, and it persists no report — this banner is the only
  # place the gap becomes visible.
  def self.config_issues(support_agent)
    issues = []
    rules  = (support_agent.json_fields || {})["extraction_rules"] || {}

    if rules.blank?
      issues << "No extraction rules configured — the agent will run but extract nothing. Re-run the support agent setup or add rules on the agent edit page."
    else
      known_ids = support_agent.entity.form_types.where(id: rules.keys.map(&:to_i)).pluck(:id)
      stale     = rules.keys.map(&:to_i) - known_ids
      issues << "Extraction rules reference form type id(s) #{stale.join(', ')} that no longer exist for this entity — re-run the support agent setup." if stale.any?
    end

    issues
  end

  private

  def initialize_agent(ctx, target:, **)
    super
    ctx[:investor_kyc] = target
    # :extract — read documents and fill the form (before the form is shown);
    # :verify  — check what is saved on the KYC against the documents (on every Save).
    # docs/kyc_doc_extractor/extract_before_form_verify_on_save.md section 7.2
    ctx[:mode] = (ctx[:mode].presence || :extract).to_sym
    ctx[:results] = []
    ctx[:extracted_data] = {}
    # Documents an LLM call failed for during a verify run: the check could not finish for them (E8)
    ctx[:check_errors] = []
    # Token usage accumulator — tracks input/output tokens per LLM call for cost estimation
    ctx[:token_usage] = { total_input: 0, total_output: 0, calls: 0 }
    true
  end

  # Groups rules by document label and sends one LLM call per document,
  # extracting all fields for that document in a single JSON-structured response.
  # After extraction, runs cross-verification and freshness checks, then stores
  # all results in investor_kyc.json_fields["extraction_results"].
  #
  # @param ctx [Hash] execution context
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @return [Boolean] true on success
  def extract_and_populate(ctx, investor_kyc:, **)
    # On Save the agent never fills fields: it checks what is saved (section 7.2)
    return verify_saved_values(ctx, investor_kyc) if ctx[:mode] == :verify

    rules = rules_for(investor_kyc)

    if rules.empty?
      ctx[:results] << { status: :skipped, message: "No extraction rules configured for this form type." }
      return true
    end

    overwrite          = (@support_agent.json_fields["overwrite_mode"] || "blank_only") == "always"
    validate_documents = [true, "true"].include?(@support_agent.json_fields["validate_documents"])
    llm                = ctx[:llm]
    progress           = ctx[:progress_callback] || ->(**) {}
    rules_by_doc       = rules.group_by { |r| r["doc_label"].to_s.strip }

    # D19: sort non-conditional documents first so their extracted values (e.g. nominee count
    # from CML) are available when evaluating conditional documents (e.g. PAN File of Nominee 1).
    rules_by_doc = rules_by_doc.sort_by { |label, _| has_condition?(investor_kyc, label) ? 1 : 0 }.to_h

    validation_results = {}
    # What the LLM read off each file; extract mode stores the validity answers, the check on Save reuses them (R11)
    readings           = document_readings(investor_kyc)
    total_docs         = rules_by_doc.count { |label, _| label.present? && !conditional_field_hidden?(investor_kyc, label) }
    initial_total      = total_docs
    doc_index          = 0
    completed_docs     = []
    conditional_total_recalculated = false

    rules_by_doc.each do |doc_label, doc_rules|
      next if doc_label.blank?

      # D19: recalculate total when entering conditional docs — non-conditional extractions
      # may have populated parent values (e.g. nominee count) that reveal previously-hidden docs.
      if has_condition?(investor_kyc, doc_label) && !conditional_total_recalculated
        conditional_total_recalculated = true
        total_docs = rules_by_doc.count { |label, _| label.present? && !conditional_field_hidden?(investor_kyc, label) }
      end

      # Skip extraction for conditional fields that are currently hidden (e.g. Board of Resolution when POA = No)
      if conditional_field_hidden?(investor_kyc, doc_label)
        Rails.logger.info("[KycDocExtractorAgent] Skipping '#{doc_label}' — conditional field hidden")
        next
      end

      doc_index += 1
      progress.call(step: :extracting, doc: doc_label, current: doc_index, total: total_docs, initial_total: initial_total, completed: completed_docs.dup)

      doc = investor_kyc.documents.find { |d| d.name.to_s.strip == doc_label }

      if doc&.file.blank?
        doc_rules.each do |rule|
          target_field = rule["target_field"].to_s.strip
          ctx[:results] << { status: :skipped, field: target_field, message: "Document '#{doc_label}' not uploaded." }
        end
        next
      end

      extractable_rules = doc_rules.reject do |rule|
        target_field = rule["target_field"].to_s.strip
        next false if overwrite

        existing = read_field(investor_kyc, target_field)
        # Still what we read from a wrong document: read it again, in case the document was replaced
        next false if value_from_invalid_doc?(investor_kyc, target_field, doc_label, existing)

        if existing.present?
          ctx[:results] << { status: :skipped, field: target_field, message: "Field already has a value." }
          true
        else
          false
        end
      end

      # When all extraction rules are skipped (blank_only mode) but validation is enabled,
      # still validate the document so a replaced wrong document is caught on re-extract.
      if extractable_rules.empty? && validate_documents
        begin
          val_result = extract_json_from_document(ctx, llm, doc, {}, validate: true, doc_label: doc_label)
          doc_valid = val_result.delete("document_valid")
          doc_note  = val_result.delete("validation_note").to_s.presence
          doc_valid = true if doc_valid.nil?
          validation_results[doc_label] = { document_valid: doc_valid, validation_note: doc_note }
          remember_validity(readings, doc, doc_label, doc_valid, doc_note)
          Rails.logger.info("[KycDocExtractorAgent] Validation #{doc_label}: valid=#{doc_valid}, note=#{doc_note.inspect}")

          # Register skipped fields in extracted_data so store_extraction_results creates entries
          # that the validation merge can mark as "invalid_doc" (same as the extraction path).
          # Use value_source: VALUE_ON_FORM because these values were never read from the document.
          if doc_valid == false
            doc_rules.each do |rule|
              tf = rule["target_field"].to_s.strip
              next if tf.blank?

              ctx[:results] << { status: :invalid_doc, field: tf, message: "Document invalid — '#{doc_label}'." }
              ctx[:extracted_data][tf] ||= { value: read_field(investor_kyc, tf).to_s, primary_doc: doc_label, value_source: VALUE_ON_FORM }
            end
          end
        rescue StandardError => e
          Rails.logger.warn("[KycDocExtractorAgent] Validation error for '#{doc_label}': #{e.message}")
        end
      end

      next if extractable_rules.empty?

      field_map = extractable_rules.each_with_object({}) do |rule, h|
        tf = rule["target_field"].to_s.strip
        pr = rule["prompt"].to_s.strip
        h[tf] = pr unless tf.blank? || pr.blank?
      end

      # Skip LLM extraction call when no fields need extracting (e.g. freshness-only rules).
      # The check_freshness method runs independently later for those rules.
      next if field_map.empty?

      begin
        # Combined validation + extraction when validate_documents is enabled
        extracted = extract_json_from_document(ctx, llm, doc, field_map, validate: validate_documents, doc_label: doc_label)

        # Parse validation result from the combined LLM response
        if validate_documents
          doc_valid = extracted.delete("document_valid")
          doc_note  = extracted.delete("validation_note").to_s.presence
          # If LLM omits document_valid, treat as valid (graceful degradation)
          doc_valid = true if doc_valid.nil?
          validation_results[doc_label] = { document_valid: doc_valid, validation_note: doc_note }
          remember_validity(readings, doc, doc_label, doc_valid, doc_note)
          Rails.logger.info("[KycDocExtractorAgent] Validation #{doc_label}: valid=#{doc_valid}, note=#{doc_note.inspect}")
        end

        # Skip writing extracted values when the document is invalid — the values aren't trustworthy.
        # Still register each field in extracted_data so store_extraction_results creates entries
        # that the validation merge can then mark as "invalid_doc".
        # Use value_source: VALUE_ON_FORM because we're reading the current form value, not extracting.
        if doc_valid == false
          extractable_rules.each do |rule|
            tf = rule["target_field"].to_s.strip
            ctx[:results] << { status: :invalid_doc, field: tf, message: "Document invalid — values not extracted from '#{doc_label}'." }
            ctx[:extracted_data][tf] ||= { value: read_field(investor_kyc, tf).to_s, primary_doc: doc_label, value_source: VALUE_ON_FORM }
          end
          Rails.logger.info("[KycDocExtractorAgent] Skipping extraction from '#{doc_label}' — document is invalid")
          next
        end

        extractable_rules.each do |rule|
          target_field = rule["target_field"].to_s.strip
          value        = extracted[target_field].to_s.strip

          # The model could not read this field (blank, "N/A", "Not visible"…): never write that
          # over the form — in overwrite mode it would replace a correct value with nothing
          unless usable_value?(value)
            ctx[:results] << { status: :not_found, field: target_field, message: "Could not read this from '#{doc_label}'." }
            Rails.logger.info("[KycDocExtractorAgent] No usable value for #{target_field} in '#{doc_label}' (got #{value.inspect})")
            next
          end

          write_field(investor_kyc, target_field, value)
          ctx[:results] << { status: :extracted, field: target_field, value: value, primary_doc: doc_label }
          ctx[:extracted_data][target_field] = { value: value, primary_doc: doc_label }
          Rails.logger.info("[KycDocExtractorAgent] Extracted #{target_field}=#{value.inspect} from '#{doc_label}'")
        end
      rescue JSON::ParserError => e
        extractable_rules.each do |rule|
          ctx[:results] << { status: :error, field: rule["target_field"].to_s.strip, message: "JSON parse error: #{e.message}" }
        end
        Rails.logger.warn("[KycDocExtractorAgent] JSON parse error for '#{doc_label}': #{e.message}")
      rescue StandardError => e
        extractable_rules.each do |rule|
          ctx[:results] << { status: :error, field: rule["target_field"].to_s.strip, message: e.message }
        end
        Rails.logger.warn("[KycDocExtractorAgent] Error extracting from '#{doc_label}': #{e.message}")
      end

      completed_docs << { doc: doc_label, step: :extracted }
      progress.call(step: :extracted, doc: doc_label, current: doc_index, total: total_docs, initial_total: initial_total, completed: completed_docs.dup)
    end

    # Extract mode stops here: cross-verify, freshness and the validity of documents without rules are
    # checked on Save, against what is saved (verify_saved_values). The validity of the documents read
    # above is kept, so a wrong file is flagged on the form before the investor reviews it (D-J).
    store_extraction_results(investor_kyc, ctx[:extracted_data], {}, {}, validation_results, rules)

    # Persist the extracted values and the results in one save
    investor_kyc.bank_change_source = "ai_extraction" if ctx[:results].any? { |r| r[:status] == :extracted }
    save_extraction(ctx, investor_kyc, readings)

    # Log total token usage for cost estimation across model comparisons
    usage = ctx[:token_usage]
    Rails.logger.info(
      "[KycDocExtractorAgent] Token usage summary for KYC ##{investor_kyc.id}: " \
      "#{usage[:calls]} LLM calls, input=#{usage[:total_input]}, output=#{usage[:total_output]}, " \
      "total=#{usage[:total_input] + usage[:total_output]}"
    )
    true
  end

  # Saves an extract run. The LLM calls take minutes and json_fields is one column written whole, so saving the copy
  # loaded at the start would wipe custom fields somebody saved meanwhile (V25, R14). Read it again under the row's
  # lock and change only what this run produced: the custom fields it filled, and the check's own keys.
  #
  # @param readings [Hash] document readings (reading_for)
  def save_extraction(ctx, investor_kyc, readings)
    extracted = investor_kyc.json_fields || {}
    # The fields this run filled that live in json_fields (the others are columns: Rails saves only changed ones)
    filled = ctx[:extracted_data].keys - InvestorKyc.column_names

    InvestorKyc.transaction do
      stored = InvestorKyc.lock.find(investor_kyc.id).json_fields || {}
      # The fields may have changed: the last check no longer describes this KYC. The confirmation
      # history is kept; the next Save starts a new check.
      verification = (stored["verification"] || {}).slice("confirmed", "history").merge("state" => "pending")
      investor_kyc.json_fields = stored.merge(extracted.slice(*filled, "extraction_results"))
                                       .merge("document_readings" => readings, "verification" => verification)
      investor_kyc.json_fields_will_change!
      investor_kyc.save(validate: false)
    end
  end

  # Verify mode (every Save): checks what is SAVED on the KYC against its documents — never fills a field.
  #
  # Cross-verify is always against the value in the DB (decision 13, E19): the KYC side of every comparison
  # is read from this record as the job loaded it, never a freshly extracted or form-posted value. The other
  # side is what the LLM read off the document. Readings are cached by the file's id, and comparisons by the
  # pair of values, so a re-save with unchanged files costs no LLM call (section 8).
  #
  # @param ctx [Hash] execution context (:run_id, :progress_callback, :llm)
  # @param investor_kyc [InvestorKyc] the KYC, as loaded by the job
  # @return [Boolean] true
  def verify_saved_values(ctx, investor_kyc)
    rules    = rules_for(investor_kyc)
    llm      = ctx[:llm]
    progress = ctx[:progress_callback] || ->(**) {}
    readings = document_readings(investor_kyc)

    # 1. Snapshot the values compared. The fingerprint is built from this snapshot, not from a later
    #    re-read, so a change made while the check runs shows as "out of date" (E19)
    compared  = rules.map { |rule| rule["target_field"].to_s.strip }.compact_blank.uniq
                     .index_with { |field| read_field(investor_kyc, field).to_s.strip }
    documents = investor_kyc.documents.to_a

    # 2. Is each uploaded file what its label says? Every document, with or without rules (validate_documents)
    validation_results = {}
    if validate_documents?
      checkable = documents.select do |doc|
        label = doc.name.to_s.strip
        label.present? && doc.file.present? && !conditional_field_hidden?(investor_kyc, label)
      end
      checkable.each_with_index do |doc, index|
        label = doc.name.to_s.strip
        progress.call(step: :validating, doc: label, current: index + 1, total: checkable.size)
        result = cached_validity(ctx, llm, doc, label, readings)
        validation_results[label] = result if result
      end
    end

    # 3. Cross-verify the saved values against the second documents
    xv_results = cross_verify_fields(ctx, investor_kyc, rules, llm, readings:, compared:)

    # 4. Freshness against today, from the documents' (cached) dates
    freshness_results = check_freshness(ctx, investor_kyc, rules, llm, readings:)

    # 5. Merge everything into the per-field results the form badges and report tab read
    store_extraction_results(investor_kyc, {}, xv_results, freshness_results, validation_results, rules, compared:)

    # 6. Store the result of this run — only if no newer Save has started another run (E14), and only the
    #    check's own keys, so nothing saved on the KYC meanwhile is overwritten (E18, V25)
    KycVerificationStore.finish_run(
      investor_kyc,
      run_id: ctx[:run_id],
      extraction_results: investor_kyc.json_fields&.dig("extraction_results") || [],
      document_readings: readings,
      result: {
        "state" => "checked",
        "checked_at" => Time.current.iso8601,
        "fields" => compared.keys,
        "fingerprint" => KycVerificationGate.fingerprint_of(compared, KycVerificationGate.document_ids(documents)),
        "errors" => ctx[:check_errors].uniq
      }
    )

    usage = ctx[:token_usage]
    Rails.logger.info("[KycDocExtractorAgent] Verify run for KYC ##{investor_kyc.id}: #{usage[:calls]} LLM calls, " \
                      "input=#{usage[:total_input]}, output=#{usage[:total_output]}")
    true
  end

  # Is the "validate_documents" switch on in the agent's configuration?
  def validate_documents?
    [true, "true"].include?(@support_agent.json_fields["validate_documents"])
  end

  # A deep copy of the stored document readings, safe to change before it is written back
  #
  # @return [Hash{String => Hash}] document label => reading (see reading_for)
  def document_readings(investor_kyc)
    stored = investor_kyc.json_fields&.dig("document_readings")
    stored.is_a?(Hash) ? stored.deep_dup : {}
  end

  # The reading kept for this file. A reading belongs to one upload: when the file is replaced (new file
  # id, V9) the old answers are dropped and the file is read again.
  #   { "file_id" =>, "valid" =>, "note" =>, "date" =>, "xv" => { field => { "prompt" =>, "value" => } } }
  #
  # @return [Hash] the (possibly new) reading, stored in readings when the file has an id
  def reading_for(readings, doc, doc_label)
    file_id = doc.file&.id.to_s
    # No id to tie the answers to: use them for this run only
    return {} if file_id.blank?

    entry = readings[doc_label]
    readings[doc_label] = { "file_id" => file_id } unless entry.is_a?(Hash) && entry["file_id"] == file_id
    readings[doc_label]
  end

  # Keeps a validity answer for this file, so the check on Save does not ask again (R11)
  def remember_validity(readings, doc, doc_label, doc_valid, doc_note)
    reading_for(readings, doc, doc_label).merge!("valid" => doc_valid, "note" => doc_note)
  end

  # Is this file what its label says? Asked once per file; the answer is kept with the file's id.
  #
  # @return [Hash, nil] { document_valid:, validation_note: }, or nil when the LLM call failed
  def cached_validity(ctx, llm, doc, doc_label, readings)
    entry = reading_for(readings, doc, doc_label)
    return { document_valid: entry["valid"], validation_note: entry["note"] } if entry.key?("valid")

    answer    = ask_document_validity(ctx, llm, doc, doc_label)
    doc_valid = answer["document_valid"]
    # The model did not say: treat as valid, as the extraction call does (graceful degradation)
    doc_valid = true if doc_valid.nil?
    doc_note  = answer["validation_note"].to_s.presence
    entry["valid"] = doc_valid
    entry["note"]  = doc_note
    ctx[:results] << { status: doc_valid ? :validated : :invalid_doc, primary_doc: doc_label, validation_note: doc_note }
    { document_valid: doc_valid, validation_note: doc_note }
  rescue StandardError => e
    # Not cached: the next Save asks again. Until then the check could not finish for this file (E8)
    ctx[:check_errors] << doc_label
    Rails.logger.warn("[KycDocExtractorAgent] Validation error for '#{doc_label}': #{e.message}")
    nil
  end

  # True when the extracted value is something worth writing to the KYC.
  #
  # @param value [String] the stripped extracted value
  # @return [Boolean]
  def usable_value?(value)
    value.present? && !NOT_FOUND_ANSWER.match?(value)
  end

  # Cross-verifies extracted field values by extracting the same field from a
  # second document and comparing the two values. Groups rules by cross_verify_doc
  # to minimise LLM calls. When the same field is cross-verified against multiple
  # documents, all results are collected and the worst-of status is used
  # (mismatch > partial_match > verified).
  #
  # @param ctx [Hash] execution context with :extracted_data
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @param rules [Array<Hash>] all extraction rules for this form type
  # @param llm [RubyLLM::Chat] language model instance
  # @param readings [Hash] document readings (reading_for): what each second document shows is cached per file
  # @param compared [Hash{String => String}, nil] the DB values to compare (verify mode's snapshot); nil reads
  #   each field from the record. Either way the KYC side is the saved value, never a freshly extracted one
  # @return [Hash] { target_field => { status:, cross_verify_doc:, cross_verify_value:, cross_verifications: [...] } }
  def cross_verify_fields(ctx, investor_kyc, rules, llm, readings: {}, compared: nil)
    xv_rules = rules.select { |r| r["cross_verify_doc"].to_s.strip.present? }
    return {} if xv_rules.empty?

    progress = ctx[:progress_callback] || ->(**) {}

    # Collect per-field XV results from all documents before merging
    per_field_xvs = Hash.new { |h, k| h[k] = [] }
    xv_by_doc = xv_rules.group_by { |r| r["cross_verify_doc"].to_s.strip }

    xv_by_doc.each do |xv_doc_label, doc_rules|
      progress.call(step: :cross_verifying, doc: xv_doc_label)
      xv_doc = investor_kyc.documents.find { |d| d.name.to_s.strip == xv_doc_label }

      if xv_doc&.file.blank?
        # XV document not uploaded — skip entirely. No XV result is created, so no stub
        # entry appears in the report for fields that were only manually entered.
        doc_rules.each do |rule|
          tf = rule["target_field"].to_s.strip
          ctx[:results] << { status: :xv_skipped, field: tf, message: "Cross-verify document '#{xv_doc_label}' not uploaded." }
        end
        next
      end

      # Build field_map for cross-verify extraction
      field_map = doc_rules.each_with_object({}) do |rule, h|
        tf = rule["target_field"].to_s.strip
        pr = rule["cross_verify_prompt"].to_s.strip.presence || rule["prompt"].to_s.strip
        h[tf] = pr unless tf.blank? || pr.blank?
      end

      begin
        xv_extracted = cross_verify_readings(ctx, llm, xv_doc, xv_doc_label, field_map, readings)

        doc_rules.each do |rule|
          tf = rule["target_field"].to_s.strip
          xv_value = xv_extracted[tf].to_s.strip
          # The KYC side is the value in the DB — what the fund will receive (decision 13)
          primary_value = (compared ? compared[tf] : read_field(investor_kyc, tf)).to_s.strip

          # Skip XV when primary value is blank — no extracted data to verify
          if primary_value.blank?
            Rails.logger.info("[KycDocExtractorAgent] XV #{tf}: skipped — primary value is blank")
            next
          end

          # XV-1 — the second document could not be read for this field: the check could not finish for it (E8). It is
          # not a mismatch — that would send the investor to fix a value that may be right — and Check again reads it anew
          unless usable_value?(xv_value)
            ctx[:check_errors] << xv_doc_label
            per_field_xvs[tf] << { status: "extracted", doc: xv_doc_label, value: nil, reason: nil }
            ctx[:results] << { status: :xv_error, field: tf, message: "Could not read #{tf} from '#{xv_doc_label}'." }
            next
          end

          if normalize_for_comparison(primary_value) == normalize_for_comparison(xv_value)
            status = "verified"
            match_reason = nil
          else
            comparison = cached_comparison(ctx, llm, tf, primary_value, xv_value, readings)
            # The call failed, so nobody knows whether the values match: the check could not finish (E8). Calling it
            # a mismatch would send the investor to fix a value that may be right
            if comparison[:reason] == COMPARE_FAILED
              ctx[:check_errors] << xv_doc_label
              per_field_xvs[tf] << { status: "extracted", doc: xv_doc_label, value: xv_value, reason: nil }
              ctx[:results] << { status: :xv_error, field: tf, message: "Could not compare with '#{xv_doc_label}'." }
              next
            end
            status = comparison[:match_status]
            match_reason = comparison[:reason]
          end

          per_field_xvs[tf] << { status: status, doc: xv_doc_label, value: xv_value, reason: match_reason }
          ctx[:results] << { status: status.to_sym, field: tf, cross_verify_doc: xv_doc_label, cross_verify_value: xv_value, match_reason: match_reason }
          Rails.logger.info("[KycDocExtractorAgent] XV #{tf}: primary=#{primary_value.inspect}, xv=#{xv_value.inspect} → #{status}#{match_reason ? " (#{match_reason})" : ""}")
        end
      rescue StandardError => e
        # The check could not finish for this document (E8); nothing is cached, the next Save asks again
        ctx[:check_errors] << xv_doc_label
        doc_rules.each do |rule|
          tf = rule["target_field"].to_s.strip
          per_field_xvs[tf] << { status: "extracted", doc: xv_doc_label, value: nil, reason: nil }
          ctx[:results] << { status: :xv_error, field: tf, message: "Cross-verify error: #{e.message}" }
        end
        Rails.logger.warn("[KycDocExtractorAgent] XV error for '#{xv_doc_label}': #{e.message}")
      end
    end

    # Merge per-field results: worst-of status, store all individual XV results
    status_priority = { "mismatch" => 0, "partial_match" => 1, "verified" => 2, "extracted" => 3 }
    results = {}
    per_field_xvs.each do |tf, xvs|
      worst = xvs.min_by { |x| status_priority[x[:status]] || 99 }
      cross_verifications = xvs.map { |x| { "doc" => x[:doc], "value" => x[:value], "status" => x[:status], "reason" => x[:reason] }.compact }
      results[tf] = {
        status: worst[:status],
        # Each document once: two rules comparing the same field with the same document read "CML, CML"
        cross_verify_doc: xvs.map { |x| x[:doc] }.compact.uniq.join(", "),
        cross_verify_value: worst[:value],
        match_reason: worst[:reason],
        cross_verifications: cross_verifications
      }
    end

    results
  end

  # What a second document shows for the cross-verified fields. Read once per file and prompt: a field is
  # asked again only when the file was replaced or its cross-verify prompt changed.
  #
  # @param field_map [Hash{String => String}] target_field => cross-verify prompt
  # @return [Hash{String => String}] target_field => value read off the document
  def cross_verify_readings(ctx, llm, xv_doc, xv_doc_label, field_map, readings)
    entry  = reading_for(readings, xv_doc, xv_doc_label)
    cached = entry["xv"].is_a?(Hash) ? entry["xv"] : {}
    # Only the fields not yet read with this exact prompt go to the LLM
    missing = field_map.reject { |field, prompt| cached.dig(field, "prompt") == prompt }

    if missing.any?
      fresh = extract_json_from_document(ctx, llm, xv_doc, missing)
      missing.each do |field, prompt|
        value = fresh[field].to_s.strip
        # XV-1 — an answer that is no reading ("", "Not visible", "N/A") is not kept: the file is read again on the next
        # Save, instead of one blurry pass deciding every later comparison until the file is replaced
        cached[field] = { "prompt" => prompt, "value" => value } if usable_value?(value)
      end
      entry["xv"] = cached
    end
    field_map.keys.index_with { |field| cached.dig(field, "value").to_s }
  end

  # Asks the LLM whether two differing values still match — once per pair of values: the same KYC value
  # against the same document value gets the same answer on the next Save without a call.
  #
  # @return [Hash] { match_status:, reason: }
  def cached_comparison(ctx, llm, field, value_a, value_b, readings)
    key   = Digest::SHA256.hexdigest([field, value_a, value_b].to_json)
    cache = readings["_comparisons"] = readings["_comparisons"].is_a?(Hash) ? readings["_comparisons"] : {}
    if (hit = cache[key])
      return { match_status: hit["match_status"], reason: hit["reason"] }
    end

    comparison = llm_compare_values(ctx, llm, field, value_a, value_b)
    # llm_compare_values answers "mismatch / Could not determine" when its call failed: not an answer to keep
    cache[key] = { "match_status" => comparison[:match_status], "reason" => comparison[:reason] } unless comparison[:reason] == COMPARE_FAILED
    comparison
  end

  # Checks document freshness by asking the LLM to extract the document date,
  # then comparing against the configured max_age_months. Deduplicates by
  # doc_label, using the strictest (minimum) max_age_months when multiple rules
  # reference the same document.
  #
  # @param ctx [Hash] execution context
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @param rules [Array<Hash>] all extraction rules for this form type
  # @param llm [RubyLLM::Chat] language model instance
  # @param readings [Hash] document readings (reading_for): each file's date is asked once and cached
  # @return [Hash] { doc_label => { freshness_status:, document_age_months:, max_age_months:, freshness_note:, document_date: } }
  def check_freshness(ctx, investor_kyc, rules, llm, readings: {})
    freshness_truthy = [true, "true"].freeze
    fresh_rules = rules.select { |r| freshness_truthy.include?(r["check_freshness"]) }
    return {} if fresh_rules.empty?

    progress = ctx[:progress_callback] || ->(**) {}
    results  = {}

    # Deduplicate by doc_label, keeping the strictest max_age_months
    by_doc = fresh_rules.group_by { |r| r["doc_label"].to_s.strip }

    by_doc.each do |doc_label, doc_rules|
      progress.call(step: :checking_freshness, doc: doc_label)
      next if doc_label.blank?

      # Skip freshness for conditional fields that are currently hidden
      if conditional_field_hidden?(investor_kyc, doc_label)
        Rails.logger.info("[KycDocExtractorAgent] Skipping freshness for '#{doc_label}' — conditional field hidden")
        next
      end

      max_age = doc_rules.map { |r| r["max_age_months"].to_i }.select(&:positive?).min
      next unless max_age

      doc = investor_kyc.documents.find { |d| d.name.to_s.strip == doc_label }

      if doc&.file.blank?
        results[doc_label] = { freshness_status: "unknown", document_age_months: nil, max_age_months: max_age, freshness_note: "Document not uploaded" }
        ctx[:results] << { status: :freshness_skipped, doc_label: doc_label, message: "Document '#{doc_label}' not uploaded." }
        next
      end

      begin
        document_date = cached_document_date(ctx, llm, doc, doc_label, readings)

        if document_date.nil?
          # Fallback to upload date
          fallback_date = doc.created_at.to_date
          age_months = months_between(fallback_date, Time.zone.today)
          freshness_status = age_months <= max_age ? "fresh" : "stale"

          results[doc_label] = {
            freshness_status: freshness_status,
            document_age_months: age_months,
            max_age_months: max_age,
            freshness_note: "Date not found on document — using upload date (#{fallback_date})",
            # The date the age is counted from, so it can be re-counted against a later day (R7)
            document_date: fallback_date.iso8601
          }
          ctx[:results] << { status: :"freshness_#{freshness_status}", doc_label: doc_label, age_months: age_months, max_age: max_age, note: "upload date fallback" }
          Rails.logger.info("[KycDocExtractorAgent] Freshness #{doc_label}: date unknown, using upload date #{fallback_date} → #{freshness_status}")
        else
          age_months = months_between(document_date, Time.zone.today)
          threshold = Time.zone.today - max_age.months
          freshness_status = document_date >= threshold ? "fresh" : "stale"

          results[doc_label] = {
            freshness_status: freshness_status,
            document_age_months: age_months,
            max_age_months: max_age,
            freshness_note: nil,
            document_date: document_date.iso8601
          }
          ctx[:results] << { status: :"freshness_#{freshness_status}", doc_label: doc_label, age_months: age_months, max_age: max_age, document_date: document_date.to_s }
          Rails.logger.info("[KycDocExtractorAgent] Freshness #{doc_label}: dated #{document_date}, #{age_months}mo old (max #{max_age}mo) → #{freshness_status}")
        end
      rescue StandardError => e
        # The check could not finish for this document (E8); the date is not cached, the next Save asks again
        ctx[:check_errors] << doc_label
        results[doc_label] = { freshness_status: "unknown", document_age_months: nil, max_age_months: max_age, freshness_note: "Error checking freshness: #{e.message}" }
        ctx[:results] << { status: :freshness_error, doc_label: doc_label, message: e.message }
        Rails.logger.warn("[KycDocExtractorAgent] Freshness error for '#{doc_label}': #{e.message}")
      end
    end

    results
  end

  # The document's own date (issue / certification date), asked once per file. "Not found" is an answer
  # too and is kept (stored as nil), so an undated document is not re-asked on every Save.
  #
  # @return [Date, nil]
  def cached_document_date(ctx, llm, doc, doc_label, readings)
    entry = reading_for(readings, doc, doc_label)
    return (entry["date"].present? ? Date.parse(entry["date"]) : nil) if entry.key?("date")

    date = extract_document_date(ctx, llm, doc)
    entry["date"] = date&.iso8601
    date
  end

  # Merges extraction, cross-verification, freshness, and validation results
  # into a single array stored in investor_kyc.json_fields["extraction_results"].
  # Each entry contains the full picture for one extracted field.
  #
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @param extracted_data [Hash] { target_field => { value:, primary_doc: } }
  # @param xv_results [Hash] from cross_verify_fields
  # @param freshness_results [Hash] from check_freshness, keyed by doc_label
  # @param validation_results [Hash] from validation step, keyed by doc_label
  # @param compared [Hash{String => String}, nil] verify mode: the DB values the check compared. Each result's
  #   primary_value is brought up to date with them, so the badge tooltip shows what was actually checked
  def store_extraction_results(investor_kyc, extracted_data, xv_results, freshness_results, validation_results = {}, rules = [], compared: nil)
    return if extracted_data.empty? && validation_results.empty? && xv_results.empty? && freshness_results.empty? && rules.empty?

    results = extracted_data.map do |target_field, data|
      entry = {
        "target_field" => target_field,
        "primary_doc" => data[:primary_doc],
        "primary_value" => data[:value],
        "value_source" => data[:value_source] || VALUE_READ,
        "status" => "extracted",
        "extracted_at" => Time.current.iso8601
      }

      # Merge document validation result (keyed by doc_label)
      if validation_results[data[:primary_doc]]
        vr = validation_results[data[:primary_doc]]
        entry["document_valid"] = vr[:document_valid]
        entry["validation_note"] = vr[:validation_note]
        # Override status to invalid_doc when validation failed
        entry["status"] = "invalid_doc" unless vr[:document_valid]
      end

      # Merge cross-verify result (only meaningful if document was valid)
      if xv_results[target_field] && entry["status"] != "invalid_doc"
        xv = xv_results[target_field]
        entry["status"] = xv[:status]
        entry["cross_verify_doc"] = xv[:cross_verify_doc]
        entry["cross_verify_value"] = xv[:cross_verify_value]
        entry["match_reason"] = xv[:match_reason] if xv[:match_reason].present?
        entry["cross_verifications"] = xv[:cross_verifications] if xv[:cross_verifications]&.any?
      end

      # Merge freshness result for this field's primary doc (skip if document was invalid)
      if freshness_results[data[:primary_doc]] && entry["status"] != "invalid_doc"
        fr = freshness_results[data[:primary_doc]]
        entry["freshness_status"] = fr[:freshness_status]
        entry["document_age_months"] = fr[:document_age_months]
        entry["max_age_months"] = fr[:max_age_months]
        entry["freshness_note"] = fr[:freshness_note]
        entry["document_date"] = fr[:document_date]
      end

      entry
    end

    # Add validation-only entries for documents that had no extraction rules
    # but were validated via standalone validation call
    docs_with_extraction = documents_with_field_results(investor_kyc, extracted_data, compared)
    validation_results.each do |doc_label, vr|
      next if docs_with_extraction.include?(doc_label)

      results << {
        "target_field" => nil,
        "primary_doc" => doc_label,
        "primary_value" => nil,
        "status" => vr[:document_valid] ? "validated" : "invalid_doc",
        "document_valid" => vr[:document_valid],
        "validation_note" => vr[:validation_note],
        "extracted_at" => Time.current.iso8601
      }
    end

    # Add freshness-only entries for documents that have freshness rules but no extraction rules
    # (e.g. Board of Resolution with only a staleness check). Uses the File-type custom field name
    # as target_field so the extraction indicator badge appears next to the upload field on the form.
    # When a validation-only entry already exists for this document, merge freshness into it
    # rather than creating a duplicate entry.
    docs_with_extraction_fields = docs_with_extraction
    freshness_results.each do |doc_label, fr|
      # Skip documents that have extraction fields — their freshness was merged above
      next if docs_with_extraction_fields.include?(doc_label)

      # If a validation-only entry exists for this document, merge freshness into it
      # and set target_field so the badge renders next to the upload field on the form
      existing_entry = results.find { |r| r["primary_doc"] == doc_label && r["target_field"].nil? }
      if existing_entry
        file_field = investor_kyc.form_type&.form_custom_fields
                       &.find { |f| f.field_type == "File" && (f.label.presence || f.name.humanize.titleize) == doc_label }
        existing_entry["target_field"] = file_field&.name || "_doc_freshness_#{doc_label.parameterize(separator: '_')}"
        existing_entry.merge!(
          "freshness_status" => fr[:freshness_status],
          "document_age_months" => fr[:document_age_months],
          "max_age_months" => fr[:max_age_months],
          "freshness_note" => fr[:freshness_note],
          "document_date" => fr[:document_date]
        )
        # Update status to reflect freshness when document was valid
        existing_entry["status"] = (fr[:freshness_status] == "stale" ? "stale" : "fresh") if existing_entry["document_valid"] != false
        next
      end

      file_field = investor_kyc.form_type&.form_custom_fields
                     &.find { |f| f.field_type == "File" && (f.label.presence || f.name.humanize.titleize) == doc_label }
      field_name = file_field&.name || "_doc_freshness_#{doc_label.parameterize(separator: '_')}"

      results << {
        "target_field" => field_name,
        "primary_doc" => doc_label,
        "primary_value" => nil,
        "status" => fr[:freshness_status] == "stale" ? "stale" : "fresh",
        "freshness_status" => fr[:freshness_status],
        "document_age_months" => fr[:document_age_months],
        "max_age_months" => fr[:max_age_months],
        "freshness_note" => fr[:freshness_note],
        "document_date" => fr[:document_date],
        "extracted_at" => Time.current.iso8601
      }
    end

    # Merge new results with existing ones — re-extracted fields update their entry,
    # previously-extracted fields that were skipped this run (blank_only mode) retain their prior result.
    # For skipped fields with XV/freshness results, update the existing entry in-place rather than replacing it.
    investor_kyc.json_fields ||= {}
    existing = investor_kyc.json_fields["extraction_results"] || []
    # A result about a whole document has no field: those are kept one per document. Keyed by the
    # (blank) field alone, only the last document's result survived, so an invalid one could be lost.
    result_key = ->(r) { r["target_field"].presence || "doc:#{r['primary_doc']}" }
    existing_by_field = existing.index_by(&result_key)
    results.each { |r| existing_by_field[result_key.call(r)] = r }

    # Apply XV results to prior-run entries for fields skipped this run (blank_only mode).
    # When no prior entry exists (e.g. extraction_results was cleared), create a stub
    # from the current KYC field value so the XV result is not silently lost.
    new_fields = results.map { |r| r["target_field"] }.compact
    xv_results.each do |target_field, xv|
      next if new_fields.include?(target_field)

      unless existing_by_field[target_field]
        # The XV stub only runs for fields that were NOT in the extraction results — the value
        # was already on the form (typed by hand, from CKYC, etc.), never extracted from a document.
        # Always label as "Pre-filled" regardless of whether the rule's document is uploaded.
        existing_by_field[target_field] = {
          "target_field" => target_field,
          "primary_doc" => "Pre-filled",
          "primary_value" => read_field(investor_kyc, target_field).to_s,
          "value_source" => VALUE_ON_FORM,
          "status" => "extracted",
          "extracted_at" => Time.current.iso8601
        }
      end

      # Include match_reason and cross_verifications so multi-doc XV results are preserved
      merge_data = {
        "status" => xv[:status],
        "cross_verify_doc" => xv[:cross_verify_doc],
        "cross_verify_value" => xv[:cross_verify_value],
        "extracted_at" => Time.current.iso8601
      }
      merge_data["match_reason"] = xv[:match_reason] if xv[:match_reason].present?
      merge_data["cross_verifications"] = xv[:cross_verifications] if xv[:cross_verifications]&.any?
      existing_by_field[target_field].merge!(merge_data)
    end

    # Apply freshness results to prior-run entries for fields skipped this run
    freshness_results.each do |doc_label, fr|
      existing_by_field.each_value do |entry|
        next if new_fields.include?(entry["target_field"])
        next unless entry["primary_doc"] == doc_label

        entry.merge!(
          "freshness_status" => fr[:freshness_status],
          "document_age_months" => fr[:document_age_months],
          "max_age_months" => fr[:max_age_months],
          "freshness_note" => fr[:freshness_note],
          "document_date" => fr[:document_date]
        )
      end
    end

    # Create stub entries for skipped fields (blank_only mode) that have no existing result.
    # Ensures every configured field gets a badge even without XV or freshness results.
    # Skip when the rule's document is not uploaded or its field is hidden (E1/E2/X1).
    rules.each do |rule|
      tf = rule["target_field"].to_s.strip
      next if tf.blank? || existing_by_field[tf]

      current_value = read_field(investor_kyc, tf).to_s
      next if current_value.blank?

      # The rule's document must be uploaded and visible for a stub to be created.
      doc_label = rule["doc_label"].to_s.strip
      next if doc_label.blank? || conditional_field_hidden?(investor_kyc, doc_label)
      next if investor_kyc.documents.find { |d| d.name.to_s.strip == doc_label }&.file.blank?

      # The placeholder loop only runs for fields that were NOT extracted — the value was already
      # on the form (typed by hand, from CKYC, etc.). Label as "Pre-filled", not the document name.
      existing_by_field[tf] = {
        "target_field" => tf,
        "primary_doc" => "Pre-filled",
        "primary_value" => current_value,
        "value_source" => VALUE_ON_FORM,
        "status" => "extracted",
        "extracted_at" => Time.current.iso8601
      }
    end

    # Verify mode: each result shows the value that was compared — the one in the DB. A value that differs
    # from what was read off the document was typed or changed by a person since, so it is theirs (VALUE_ON_FORM):
    # apply_validation below then does not mistake it for a value read from a wrong document.
    compared&.each do |field, value|
      entry = existing_by_field[field]
      next if entry.nil?

      # No cross-verify result this run (the field is blank, or has no second document): the last run's
      # verdict was about another value, so it must not stand as this run's Mismatch
      if xv_results[field].nil? && XV_STATUSES.include?(entry["status"])
        entry.except!("cross_verify_doc", "cross_verify_value", "match_reason", "cross_verifications")
        entry["status"] = "extracted"
      end
      next if entry["primary_value"].to_s.strip == value.to_s

      entry.merge!("primary_value" => value, "value_source" => VALUE_ON_FORM)
    end

    # Apply this run's validation to every result of the document, including those of fields skipped
    # this run and of earlier runs: the document may have been replaced since, by a right or a wrong one.
    validation_results.each do |doc_label, vr|
      existing_by_field.each_value do |entry|
        apply_validation(investor_kyc, entry, vr) if entry["primary_doc"] == doc_label
      end
    end

    investor_kyc.json_fields["extraction_results"] = existing_by_field.values
    investor_kyc.json_fields_will_change!
  end

  # The documents whose results are about fields. Their validity and freshness are merged into those field
  # results, so they get no separate whole-document result (that would show the document twice).
  # Extract mode: the documents read this run. Verify mode reads nothing into fields, so it is the
  # documents that already have field results from the extract run.
  def documents_with_field_results(investor_kyc, extracted_data, compared)
    docs = extracted_data.values.pluck(:primary_doc)
    if compared
      stored = Array(investor_kyc.json_fields&.dig("extraction_results")).grep(Hash)
      docs += stored.select { |r| compared.key?(r["target_field"]) }.pluck("primary_doc")
    end
    docs.compact.uniq
  end

  # Updates one stored result with whether its document is the right one.
  def apply_validation(investor_kyc, entry, validation)
    unless validation[:document_valid]
      entry.merge!("document_valid" => false, "validation_note" => validation[:validation_note], "status" => "invalid_doc")
      return
    end

    # The right document is there now, but the form still holds the value read from the wrong one
    # (this run could not read the field). Keep the flag: clearing it would pass a wrong value.
    current_value = read_field(investor_kyc, entry["target_field"]).to_s if entry["target_field"].present?
    return if entry["document_valid"] == false && entry["primary_value"].present? &&
              entry["value_source"] != VALUE_ON_FORM && entry["primary_value"].to_s.strip == current_value.to_s.strip

    was_invalid = entry["status"] == "invalid_doc"
    entry["document_valid"] = true
    entry["validation_note"] = validation[:validation_note]
    return unless was_invalid

    if entry["primary_value"].present? || current_value.present?
      # Somebody has typed the value since, or it was always theirs: the result now shows that value
      entry.merge!("status" => "extracted", "primary_value" => current_value, "value_source" => VALUE_ON_FORM)
    else
      # A result about the document only
      entry["status"] = "validated"
    end
  end

  # Does the form still hold exactly what an earlier run read from a document that failed validation?
  # Only then may Blank Only mode read the field again: a value a person typed, or changed since, is
  # theirs. Results stored before value_source existed do not say, so they are never overwritten.
  def value_from_invalid_doc?(investor_kyc, target_field, doc_label, current_value)
    previous = investor_kyc.extraction_results.find { |result| result["target_field"] == target_field }
    previous.present? && previous["document_valid"] == false && previous["primary_doc"] == doc_label &&
      previous["value_source"] == VALUE_READ && previous["primary_value"].to_s.strip == current_value.to_s.strip
  end

  # Returns extraction rules array for the KYC's form_type_id.
  def rules_for(investor_kyc)
    extraction_rules = @support_agent.json_fields["extraction_rules"] || {}
    form_type_id     = investor_kyc.form_type_id&.to_s
    return [] if form_type_id.blank?

    extraction_rules[form_type_id] || []
  end

  # Checks whether a document's File-type custom field is conditionally hidden
  # based on the current value of its parent field. Mirrors the form_custom_fields
  # JS conditional logic so the agent skips extraction/freshness for hidden docs.
  #
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @param doc_label [String] the document label to check
  # @return [Boolean] true if the field is conditional and currently hidden
  def conditional_field_hidden?(investor_kyc, doc_label)
    return false if investor_kyc.form_type.blank?

    file_field = investor_kyc.form_type.form_custom_fields
                   .find { |f| f.field_type == "File" && (f.label.presence || f.name.humanize.titleize) == doc_label }
    return false unless file_field&.condition_on.present?

    parent_value = read_field(investor_kyc, file_field.condition_on).to_s.strip.downcase
    match_value  = file_field.condition_params.to_s.strip.downcase
    criteria     = file_field.condition_criteria.to_s

    matched = case criteria
              when "eq"       then parent_value == match_value
              when "not_eq"   then parent_value != match_value
              when "contains" then parent_value.include?(match_value) || match_value.include?(parent_value)
              when "gt"       then parent_value.to_f > match_value.to_f
              when "gte"      then parent_value.to_f >= match_value.to_f
              when "lt"       then parent_value.to_f < match_value.to_f
              when "lte"      then parent_value.to_f <= match_value.to_f
              else true
              end

    # condition_state is always "show" — field shows when matched, hides when not
    !matched
  end

  # Checks whether a doc_label's FormCustomField has any condition defined,
  # regardless of current value. Used for extraction ordering (D19).
  #
  # @param investor_kyc [InvestorKyc] the target KYC record
  # @param doc_label [String] the document label to check
  # @return [Boolean] true if the field has a condition_on defined
  def has_condition?(investor_kyc, doc_label)
    return false if investor_kyc.form_type.blank?

    file_field = investor_kyc.form_type.form_custom_fields
                   .find { |f| f.field_type == "File" && (f.label.presence || f.name.humanize.titleize) == doc_label }
    file_field&.condition_on.present?
  end

  # Reads field value from DB column or json_fields.
  def read_field(investor_kyc, field)
    if InvestorKyc.column_names.include?(field)
      investor_kyc.public_send(field)
    else
      investor_kyc.json_fields&.dig(field)
    end
  end

  # Writes extracted value to DB column or json_fields.
  def write_field(investor_kyc, field, value)
    if InvestorKyc.column_names.include?(field)
      investor_kyc.public_send(:"#{field}=", value)
    else
      investor_kyc.json_fields ||= {}
      investor_kyc.json_fields[field] = value
      investor_kyc.json_fields_will_change!
    end
  end

  # Sends one LLM call with a JSON prompt covering all fields in field_map,
  # then parses and returns the resulting Hash. When validate: true, the prompt
  # also asks the LLM to verify the document matches its label — combined into
  # the same call for zero additional cost.
  #
  # @param ctx [Hash] execution context (for token tracking)
  # @param llm [RubyLLM::Chat] language model instance
  # @param doc [Document] the uploaded document
  # @param field_map [Hash] { target_field => extraction_prompt }
  # @param validate [Boolean] whether to include document validation in the prompt
  # @param doc_label [String] the document label for validation context
  # @return [Hash] parsed JSON with extracted values (and document_valid/validation_note when validating)
  def extract_json_from_document(ctx, llm, doc, field_map, validate: false, doc_label: nil)
    validation_block = if validate && doc_label.present? && field_map.any?
                         <<~VBLOCK
                           First, verify: This document is labeled as "#{doc_label}".
                           Based on its contents, does it match this label?

                           Then extract the following fields from the document:
                         VBLOCK
                       elsif validate && doc_label.present?
                         <<~VBLOCK
                           Verify: This document is labeled as "#{doc_label}".
                           Based on its contents, does it match this label?
                         VBLOCK
                       else
                         "Extract the following fields from the document:\n"
                       end

    fields_block = field_map.map { |field, extraction_prompt| "#{field}: #{extraction_prompt}" }.join("\n")

    response_format = if validate
                        '{"document_valid": true/false, "validation_note": "<short reason>", "field1": "value1", ...}'
                      else
                        '{"field1": "value1", "field2": "value2", ...}'
                      end

    prompt = <<~PROMPT
      #{validation_block}#{fields_block}

      Reply strictly in JSON with the format:
      #{response_format}
    PROMPT

    raw     = llm.ask(prompt, with: [doc.file.url])
    track_token_usage(ctx, raw, "extract #{doc_label || 'document'}")
    content = extract_plain_text(raw)
    content = content.sub(/\A```(?:json)?/i, "").sub(/```$/, "").strip
    Rails.logger.info("[KycDocExtractorAgent] LLM response for '#{doc_label || 'extraction'}': #{content}")
    JSON.parse(content)
  end

  # Asks the LLM whether one uploaded file matches its label (the verify run's validity question; documents
  # with extraction rules were usually answered already by the combined extraction call, R11).
  #
  # @param ctx [Hash] execution context (for token tracking)
  # @param llm [RubyLLM::Chat] language model instance
  # @param doc [Document] the uploaded document
  # @param doc_label [String] its label
  # @return [Hash] { "document_valid" => Boolean, "validation_note" => String }
  def ask_document_validity(ctx, llm, doc, doc_label)
    prompt = <<~PROMPT
      This document is labeled as "#{doc_label}".
      Based on its contents, does it match this label?

      Reply strictly in JSON with the format:
      {"document_valid": true/false, "validation_note": "<short reason>"}
    PROMPT

    raw = llm.ask(prompt, with: [doc.file.url])
    track_token_usage(ctx, raw, "validate #{doc_label}")
    content = extract_plain_text(raw)
    content = content.sub(/\A```(?:json)?/i, "").sub(/```$/, "").strip
    Rails.logger.info("[KycDocExtractorAgent] Validation #{doc_label}: #{content}")
    JSON.parse(content)
  end

  # Asks the LLM to extract the date from a document. Returns a Date or nil.
  #
  # @param ctx [Hash] execution context (for token tracking)
  # @param llm [RubyLLM::Chat] language model instance
  # @param doc [Document] the uploaded document
  # @return [Date, nil] the extracted date or nil if unreadable
  def extract_document_date(ctx, llm, doc)
    prompt = <<~PROMPT
      What is the issue date, certification date, or most recent date on this document?
      Return ONLY a date in YYYY-MM-DD format, nothing else.
      If you cannot determine the date, return 'UNKNOWN'.
    PROMPT

    raw = llm.ask(prompt, with: [doc.file.url])
    track_token_usage(ctx, raw, "freshness date #{doc.name}")
    content = extract_plain_text(raw)
    return nil if content.upcase.include?("UNKNOWN")

    Date.parse(content)
  rescue Date::Error
    nil
  end

  # Normalises a value for comparison by stripping whitespace, downcasing, and
  # collapsing internal spaces.
  #
  # @param value [Object] the value to normalise
  # @return [String] normalised string
  def normalize_for_comparison(value)
    value.to_s.strip.downcase.gsub(/\s+/, "")
  end

  # Asks the LLM to compare two extracted values and classify as match, partial_match, or mismatch.
  # Used when normalised values differ — avoids false mismatches for minor differences
  # like a missing pincode in an address.
  #
  # @param ctx [Hash] execution context (for token tracking)
  # @param llm [RubyLLM::Chat] language model instance
  # @param field_name [String] the field being compared (for context in the prompt)
  # @param value_a [String] primary extracted value
  # @param value_b [String] cross-verify extracted value
  # @return [Hash] { match_status: "match"|"partial_match"|"mismatch", reason: String }
  def llm_compare_values(ctx, llm, field_name, value_a, value_b)
    prompt = <<~PROMPT
      Compare these two extracted values for the field "#{field_name}".

      Value A: #{value_a}
      Value B: #{value_b}

      Determine if they are:
      - "match" — identical or equivalent (only formatting/case differences)
      - "partial_match" — substantially the same but one has missing or extra information (e.g. address without pincode, abbreviated name)
      - "mismatch" — clearly different values

      Return ONLY a JSON object: {"match_status": "match"|"partial_match"|"mismatch", "reason": "brief explanation"}
    PROMPT

    raw = llm.ask(prompt)
    track_token_usage(ctx, raw, "compare #{field_name}")
    content = extract_plain_text(raw)
    parsed = JSON.parse(content.gsub(/```json\s*|```/, "").strip)
    status = parsed["match_status"].to_s.strip

    # Map "match" to "verified" for consistency with existing status names
    status = "verified" if status == "match"
    status = "mismatch" unless %w[verified partial_match mismatch].include?(status)

    { match_status: status, reason: parsed["reason"].to_s.strip }
  rescue JSON::ParserError, StandardError => e
    Rails.logger.warn("[KycDocExtractorAgent] LLM compare error: #{e.message}")
    { match_status: "mismatch", reason: COMPARE_FAILED }
  end

  # Calculates the number of months between two dates.
  #
  # @param from_date [Date] the earlier date
  # @param to_date [Date] the later date
  # @return [Integer] number of months
  def months_between(from_date, to_date)
    ((to_date.year * 12) + to_date.month) - ((from_date.year * 12) + from_date.month)
  end

  # Unwrap RubyLLM::Message or plain string response.
  def extract_plain_text(raw)
    text = if raw.is_a?(RubyLLM::Message)
             raw.content.to_s
           else
             raw.to_s
           end
    text.strip
  end

  # Accumulates token usage from an LLM response into ctx[:token_usage] and logs per-call counts.
  # @param ctx [Hash] execution context with :token_usage accumulator
  # @param response [RubyLLM::Message] the raw LLM response
  # @param label [String] human-readable label for the log line (e.g. "extract PAN Card")
  def track_token_usage(ctx, response, label)
    return unless response.is_a?(RubyLLM::Message) && response.tokens

    input  = response.tokens.input.to_i
    output = response.tokens.output.to_i
    usage  = ctx[:token_usage]
    usage[:total_input]  += input
    usage[:total_output] += output
    usage[:calls]        += 1
    Rails.logger.info("[KycDocExtractorAgent] Tokens for #{label}: input=#{input}, output=#{output}")
  end
end
