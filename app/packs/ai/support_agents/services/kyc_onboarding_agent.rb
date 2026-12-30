class KycOnboardingAgent < SupportAgentService
  DESCRIPTION = "Orchestrates a multi-step verification pipeline for InvestorKYC records, validating fields and documents.".freeze

  # The pattern AmlApiResponseService accepts a PAN in; any other PAN is screened as "no PAN"
  AML_PAN_FORMAT = /\A[A-Z]{5}\d{4}[A-Z]\z/

  LONG_DESCRIPTION = <<~DESC.freeze
    Orchestrates a complete KYC verification pipeline for each InvestorKYC record in the entity.
    Targets completed KYC records and runs a fixed sequence of validation steps.

    Steps:
    • Field Completeness — checks that all mandatory fields (defined in FormCustomField) are populated.
    • Document Presence — verifies required document types (Tax ID, Address Proof, Bank Details) have been uploaded.
    • Document Validity — validates document content and labels against expected criteria.
    • Field-to-Document Consistency — ensures field values match the uploaded document data.
    • Expiry Status — flags documents approaching or past their expiry date.
    • Send Reminders — notifies investors about missing or expiring items.
    • Trigger AML — automatically initiates AML screening once all checks pass. Each KYC is screened
      once: it is screened again only when its name, PAN, birth year or additional AML names change,
      never when its AML status was set manually. Setting "aml_recheck_days" (e.g. 365) also
      re-screens results older than that many days.

    Supports both scheduled (daily/weekly) and event-driven runs (on new InvestorKyc, document
    upload, or field update). Results are saved as SupportAgentReports with per-step issue tracking.
  DESC

  # Used when launching for a single InvestorKYC record (not a full entity batch).
  SINGLE_LONG_DESCRIPTION = <<~DESC.freeze
    Runs a complete KYC verification pipeline for this investor KYC record.
    Checks field completeness, document presence, validity, and expiry, then
    sends any reminders and triggers AML screening if all checks pass.

    Steps:
    • Field Completeness — checks that all mandatory fields are populated.
    • Document Presence — verifies required document types have been uploaded.
    • Document Validity — validates document content and labels against expected criteria.
    • Field-to-Document Consistency — ensures field values match the uploaded documents.
    • Expiry Status — flags documents approaching or past their expiry date.
    • Send Reminders — notifies this investor about missing or expiring items.
    • Trigger AML — initiates AML screening once all checks pass, unless this KYC was already
      screened with the same details (or its AML status was set manually).
  DESC

  STEP_LABELS = {
    initialize_agent: "Initialize",
    check_field_completeness: "Field Completeness",
    check_document_presence: "Document Presence",
    check_document_validity: "Document Validity",
    check_field_to_document_consistency: "Field-Doc Consistency",
    check_expiry_status: "Expiry Status",
    send_reminders: "Send Reminders",
    trigger_aml_if_complete: "Trigger AML",
    generate_progress_reports: "Save Report"
  }.freeze

  # KycOnboardingAgent orchestrates a multi-step verification pipeline
  # for InvestorKYC records. It checks fields, validates documents
  # against expected content/labels, ensures consistency, creates reports,
  # sends necessary reminders, and triggers AML screening if complete.
  #
  # This service inherits from AgentBaseService, leveraging Trailblazer's
  # `step` construct to define a linear pipeline of operations with
  # shared execution context.
  step :initialize_agent

  # == Triggers ==
  # - Scheduled runs (daily, weekly, etc.)
  # - Event runs (on new InvestorKyc, document upload, field update)

  # == Inputs ==
  # - InvestorKyc record
  # - FormCustomField (mandatory/optional rules)
  # - Uploaded documents (Tax ID, Address Proof, Bank Details)
  # - Document-to-field mapping
  # - Ad-hoc check prompts
  # - Reminder configuration

  # == Core Functions ==
  step :check_field_completeness
  step :check_document_presence
  step :check_document_validity
  step :check_field_to_document_consistency
  step :check_expiry_status
  step :generate_progress_reports
  step :send_reminders
  step :trigger_aml_if_complete

  # == Execution & State ==
  # Runs static sequence of checks in order
  # Maintains task state: completed, skipped, failed, pending review
  # Preserves history for reporting

  # == Success Criteria ==
  # - No investor marked complete with missing fields/docs
  # - Mismatches consistently detected
  # - Reports auto-reflect trends
  # - Reminders correctly triggered and contextual
  # - AML checks auto-triggered on completion

  def targets(entity_id)
    # Include entity: :entity_setting to avoid N+1 queries when
    # trigger_aml_if_complete checks entity.entity_setting.aml_enabled
    # and entity.employees.active.first for each KYC record.
    # Only completed KYCs — verified ones are already reviewed and don't need agent runs
    InvestorKyc.where(entity_id: entity_id, submission_status: "completed").includes(:documents, :investor, entity: :entity_setting)
  end

  # Human descriptions of the steps each json_fields toggle gates.
  CHECK_TOGGLES = {
    "validate_fields"    => "the KYC field completeness check",
    "validate_documents" => "the document presence/validity checks",
    "check_expiry"       => "the KYC expiry check",
    "send_reminder"      => "expiry reminder emails",
    "trigger_aml"        => "automatic AML screening"
  }.freeze

  # Setup health check — unset toggles silently skip validations, letting a
  # KYC report come back clean with nothing actually checked.
  def self.config_issues(support_agent)
    fields = support_agent.json_fields || {}
    issues = missing_toggle_issues(support_agent, CHECK_TOGGLES)

    # A blank value now falls back to the 60/30/15 defaults (see
    # expiry_warning_thresholds) — still worth surfacing so the admin knows
    # their empty setting isn't doing what a literal reading suggests.
    if toggle_on?(support_agent, "check_expiry") && fields.key?("expiry_warning_days") && fields["expiry_warning_days"].to_s.strip.blank?
      issues << "'expiry_warning_days' is blank — default thresholds (60,30,15 days) will be used. Set explicit day thresholds like '60,30,15' or remove the field."
    end

    issues
  end

  # Stored as the issue's field name when a US KYC has neither an ABA routing number nor a Swift code
  US_BANK_CODE_FIELD = "aba_routing_number_or_swift_code".freeze

  # Label of a field whose name depends on the deployment (APP_LOCALE), as the KYC form shows it: ifsc_code is
  # "IFSC Code" in India and "Swift Code" in the US. Reports store the field name, so old reports are labelled too.
  #
  # @param field [String] the field name stored in a report's issue
  # @return [String, nil] nil when the field has no regional label (the caller humanizes the name)
  def self.regional_field_label(field)
    locale = ENV.fetch("APP_LOCALE", "en").to_sym
    case field.to_s.downcase
    when "ifsc_code" then I18n.t("investor_kyc.bank_routing_number", locale: locale)
    when "pan" then locale == :'en-US' ? I18n.t("investor_kyc.tax_id", locale: locale) : "PAN"
    when "tax_id" then InvestorKyc.human_attribute_name(:tax_id)
    when US_BANK_CODE_FIELD then "ABA Routing Number / #{I18n.t('investor_kyc.bank_routing_number', locale: locale)}"
    end
  end

  # Generic prompt used by check_document_validity when no custom
  # validation_prompt is configured for a document in the setup table.
  DEFAULT_VALIDITY_PROMPT = <<~PROMPT.freeze
    The document is labeled as "%{label}".
    Based on its contents, does it match this label?
    Reply strictly in JSON with the format:
    {"matches": true/false, "explanation": "<short reason>"}
  PROMPT

  private

  # Initializes the agent with the investor_kyc under review.
  # Sets up the shared context including issue tracking hashes.
  #
  # @param ctx [Hash] Trailblazer execution context
  # @param investor_kyc [InvestorKyc] record under verification
  # @return [Boolean] truthy if KYC is completed and eligible for processing
  def initialize_agent(ctx, target:, **)
    super
    report = ctx[:support_agent_report]
    mark_step_running(report, :initialize_agent) if report
    investor_kyc = target
    # Initialize execution ctx with a single investor_kyc
    # Setup history, logging, or state tracking for this run
    Rails.logger.debug { "[KycOnboardingAgent] Initializing agent for InvestorKyc ID=#{investor_kyc.id}" }
    ctx[:investor_kyc] = investor_kyc
    ctx[:issues] = { field_issues: [], document_issues: [], aml_report: [] }
    mark_step_success(report, :initialize_agent, message: "Initialized for InvestorKyc #{investor_kyc.id}") if report
    # Only process if completed by investor and agent is enabled
    investor_kyc.completed_by_investor && @support_agent.enabled?
  end

  # Verifies required attributes and custom fields are populated
  # with valid values that are not placeholders (N/A, UNKNOWN, etc.).
  #
  # @param ctx [Hash] execution context including issues
  # @param investor_kyc [InvestorKyc] record being checked
  # @return [Hash] updated context
  def check_field_completeness(ctx, investor_kyc:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :check_field_completeness) if report

    if enabled?("validate_fields")

      Rails.logger.debug { "[KycOnboardingAgent] Starting field completeness check for InvestorKyc ID=#{investor_kyc.id}" }

      # Common invalid tokens used as placeholders that must be treated as invalid
      invalid_tokens = %w[N/A NA UNKNOWN UNK NONE TEST --].map(&:downcase)

      validate_required_attributes(ctx, investor_kyc, invalid_tokens)
      validate_custom_fields(ctx, investor_kyc, invalid_tokens)

      mark_step_success(report, :check_field_completeness, message: "Checked fields - #{ctx[:issues][:field_issues].count} issues") if report

      Rails.logger.debug { "[KycOnboardingAgent] Field completeness check completed. Issues found: #{ctx[:issues][:field_issues].count}" }
      ctx
    else
      Rails.logger.debug { "[KycOnboardingAgent] Field validation is disabled, skipping check." }
      mark_step_skipped(report, :check_field_completeness, message: "Disabled") if report
      true
    end
  end

  # Validates all required DB attributes (from schema or validators)
  # ensuring they are not empty or invalid tokens.
  #
  # @param ctx [Hash] execution context
  # @param investor_kyc [InvestorKyc]
  # @param invalid_tokens [Array<String>] recognized invalid values
  def validate_required_attributes(ctx, investor_kyc, invalid_tokens)
    required_db_columns = investor_kyc.class.columns.select { |c| !c.null && c.default.nil? }.map(&:name)
    required_validated_fields = investor_kyc.class._validators.select do |_, validators|
      validators.any?(ActiveModel::Validations::PresenceValidator)
    end.keys.map(&:to_s)
    required_attrs = (required_db_columns | required_validated_fields)
    invalid_count = 0

    # us-spv-investor-onboarding — a US KYC has a tax ID instead of a PAN
    if InvestorKyc.us_tax_id?
      required_attrs -= ["PAN"]
      if investor_kyc.tax_id.blank? || invalid_tokens.include?(investor_kyc.tax_id.downcase)
        ctx[:issues][:field_issues] << { type: :invalid_field_value, message: "tax_id", value: nil, severity: :blocking, step: :field_completeness }
        invalid_count += 1
      end
    end

    # US deployments: a domestic investor has an ABA routing number and often no Swift code (ifsc_code), so either
    # one is enough, and one issue is raised when both are missing. India still requires ifsc_code, in the loop below.
    if InvestorKyc.aba_routing_enabled?
      required_attrs -= ["ifsc_code"]
      bank_codes = [investor_kyc.aba_routing_number, investor_kyc.ifsc_code].map { |code| code.to_s.strip.downcase }
      if bank_codes.all? { |code| code.empty? || invalid_tokens.include?(code) }
        ctx[:issues][:field_issues] << { type: :invalid_field_value, message: US_BANK_CODE_FIELD, value: investor_kyc.ifsc_code,
                                         severity: :blocking, step: :field_completeness }
        invalid_count += 1
      end
    end

    required_attrs.each do |attr|
      value = investor_kyc.public_send(attr)
      next unless value.is_a?(String)

      str_val = value.strip
      next unless str_val.empty? || invalid_tokens.include?(str_val.downcase)

      Rails.logger.debug { "[KycOnboardingAgent] Invalid required field detected: #{attr}=#{value.inspect}" }
      ctx[:issues][:field_issues] << { type: :invalid_field_value, message: attr, value: value, severity: :blocking, step: :field_completeness }
      invalid_count += 1
    end

    ctx[:issues][:field_issues] << { type: :info, message: "All required fields are filled", severity: :success, step: :field_completeness } if invalid_count.zero?

    true
  end

  # Validates custom form fields according to type-specific logic.
  # For select fields, ensures value belongs to defined options.
  # For text/other, ensures non-empty and not in invalid tokens.
  def validate_custom_fields(ctx, investor_kyc, invalid_tokens)
    invalid_count = 0

    investor_kyc.required_fields_for.each do |fcf|
      value = investor_kyc.json_fields[fcf.name]
      str_val = value.to_s.strip

      if fcf.field_type == "File"
        next # Skip file fields here, handled in document presence check
      elsif fcf.field_type == "Select"
        options = fcf.meta_data.split(",").map(&:strip).compact_blank
        unless options.include?(str_val) || str_val.empty?
          ctx[:issues][:field_issues] << { type: :invalid, message: fcf.name, value: value, severity: :blocking, step: :field_completeness }
          Rails.logger.debug { "[KycOnboardingAgent] Invalid select field value for #{fcf.name}: #{value.inspect}" }
          invalid_count += 1
        end
      elsif str_val.empty? || invalid_tokens.include?(str_val.downcase)
        ctx[:issues][:field_issues] << { type: :invalid, message: fcf.name, value: value, severity: :blocking, step: :field_completeness }
        Rails.logger.debug { "[KycOnboardingAgent] Invalid JSON field detected: #{fcf.name}=#{value.inspect}" }
        invalid_count += 1
      end
    end

    ctx[:issues][:field_issues] << { type: :info, message: "All custom fields are filled", severity: :success, step: :field_completeness } if invalid_count.zero?
  end

  # Verifies all required documents (from form fields and support_agent config)
  # are uploaded by the investor.
  def check_document_presence(ctx, investor_kyc:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :check_document_presence) if report
    super(ctx, model: investor_kyc, support_agent: support_agent)
    mark_step_success(report, :check_document_presence, message: "Documents checked") if report
    true
  end

  # Uses LLM to validate uploaded documents against their expected labels.
  # Iterates over documents configured in doc_verification_rules where
  # validate: true (or validate key absent, for backward compatibility).
  # Uses the custom validation_prompt if configured, otherwise falls back
  # to the generic "does this match its label?" prompt.
  # Returns true in all branches so Trailblazer continues to the next step.
  def check_document_validity(ctx, investor_kyc:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :check_document_validity) if report

    if enabled?("validate_documents")
      llm = ctx[:llm]
      docs_to_validate = validity_rules_from_setup
      Rails.logger.info { "[KycOnboardingAgent][DocValidity] Rules from setup: #{docs_to_validate.map { |r| r[:doc_label] }.join(', ')}" }

      if docs_to_validate.empty?
        Rails.logger.debug { "[KycOnboardingAgent] No documents configured for validity check." }
        mark_step_success(report, :check_document_validity, message: "No documents configured") if report
        return true
      end

      docs_to_validate.each do |rule|
        doc = investor_kyc.documents.find { |d| d.name.to_s.downcase == rule[:doc_label].downcase }
        unless doc
          Rails.logger.debug { "[KycOnboardingAgent] Document '#{rule[:doc_label]}' not found on KYC ID=#{investor_kyc.id}, skipping validity check" }
          next
        end

        Rails.logger.debug { "[KycOnboardingAgent] Starting document validity check for #{doc.name} on InvestorKyc ID=#{investor_kyc.id}" }
        validate_single_document(ctx, llm, doc, rule[:validation_prompt])
      end

      Rails.logger.debug { "[KycOnboardingAgent] Document validity check finished. Issues found: #{ctx[:issues][:document_issues].count}" }
    else
      Rails.logger.debug { "[KycOnboardingAgent] Document validation is disabled, skipping check." }
      mark_step_skipped(report, :check_document_validity, message: "Disabled") if report
    end
    mark_step_success(report, :check_document_validity, message: "Document validity checked") if report
    true
  end

  # Delegates consistency verification between documents and fields
  # to the SupportAgent instance already configured.
  # Returns true in all branches so Trailblazer continues to the next step.
  def check_field_to_document_consistency(ctx, investor_kyc:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :check_field_to_document_consistency) if report

    if enabled?("validate_documents")
      support_agent.check_field_to_document_consistency(ctx, investor_kyc)
      Rails.logger.debug { "[KycOnboardingAgent] Field-to-document consistency check finished. Issues found: #{ctx[:issues][:document_issues].count}" }
    else
      Rails.logger.debug { "[KycOnboardingAgent] Document validation is disabled, skipping field-to-document consistency check." }
      mark_step_skipped(report, :check_field_to_document_consistency, message: "Disabled") if report
    end
    # Explicit true so Trailblazer does not route to the failure track regardless
    # of what support_agent.check_field_to_document_consistency returns.
    mark_step_success(report, :check_field_to_document_consistency, message: "Consistency checked") if report
    true
  end

  # Generates per-investor/fund reports summarizing issues and state.
  # Stores report as persisted SupportAgentReport record.
  def generate_progress_reports(ctx, investor_kyc:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :generate_progress_reports) if report
    super(ctx, model: investor_kyc, support_agent: support_agent)
    if report
      mark_step_success(report, :generate_progress_reports, message: "Report saved")
      has_blocking = ctx[:issues][:field_issues].any? { |i| i[:severity] == :blocking } ||
                      ctx[:issues][:document_issues].any? { |i| i[:severity] == :blocking }
      finalize_report(report, status: has_blocking ? "blocked" : "ready")
    end
    true
  end

  # Checks whether the KYC record is expired or approaching expiry.
  # Adds a blocking issue if expired, a warning if within configured thresholds.
  #
  # Configurable via json_fields:
  #   check_expiry        — "true"/"false" (default true)
  #   expiry_warning_days — comma-separated day thresholds, e.g. "60,30,15"
  def check_expiry_status(ctx, investor_kyc:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :check_expiry_status) if report

    unless enabled?("check_expiry")
      Rails.logger.debug { "[KycOnboardingAgent] Expiry check disabled, skipping." }
      mark_step_skipped(report, :check_expiry_status, message: "Disabled") if report
      return true
    end

    expiry_date = investor_kyc.expiry_date

    if expiry_date.nil?
      ctx[:issues][:field_issues] << { type: :info, message: "No expiry date set", severity: :success, step: :expiry_status }
      mark_step_success(report, :check_expiry_status, message: "No expiry date set") if report
      return true
    end

    # Use Time.zone.today so the date is evaluated in the Rails application timezone,
    # not the OS system timezone. Date.today can be off by a day near midnight
    # when the server timezone differs from the configured app timezone.
    days_remaining = (expiry_date - Time.zone.today).to_i
    warning_thresholds = expiry_warning_thresholds

    if investor_kyc.expired?
      ctx[:issues][:field_issues] << {
        type: :kyc_expired,
        message: "KYC expired on #{expiry_date}",
        severity: :blocking,
        step: :expiry_status
      }
      Rails.logger.warn { "[KycOnboardingAgent] KYC expired for InvestorKyc ID=#{investor_kyc.id}" }
      # "Check complete" prefix — the STEP succeeded (it ran and found the problem);
      # without it the green step badge next to "Expired" confuses step-UI readers.
      mark_step_success(report, :check_expiry_status, message: "Check complete — expired on #{expiry_date}") if report
    elsif warning_thresholds.any? { |d| days_remaining <= d }
      ctx[:issues][:field_issues] << {
        type: :kyc_expiring_soon,
        message: "KYC expires in #{days_remaining} day(s) on #{expiry_date}",
        severity: :warning,
        step: :expiry_status,
        # days_remaining lets send_reminders compute the reminder milestone band
        # without re-deriving dates from the message string
        days_remaining: days_remaining
      }
      Rails.logger.info { "[KycOnboardingAgent] KYC expiring soon for InvestorKyc ID=#{investor_kyc.id}: #{days_remaining} days remaining" }
      mark_step_success(report, :check_expiry_status, message: "Expires in #{days_remaining} days") if report
    else
      ctx[:issues][:field_issues] << {
        type: :info,
        message: "KYC valid until #{expiry_date} (#{days_remaining} days remaining)",
        severity: :success,
        step: :expiry_status
      }
      mark_step_success(report, :check_expiry_status, message: "Valid until #{expiry_date}") if report
    end
    true
  end

  # Sends expiry alert emails when blocking or warning expiry issues are found.
  #
  # Reminder cadence: ONE email per milestone band, not one per run. The bands
  # are the configured thresholds (default 60/30/15 days) plus "expired" — so a
  # KYC gets at most 4 reminders across its expiry lifecycle instead of one per
  # scheduled run (which spammed every active employee daily). The last-sent
  # band is persisted on the SupportAgentReport (which generate_progress_reports
  # merges rather than replaces, so the marker survives subsequent runs).
  #
  # Configurable via json_fields:
  #   send_reminder — "true"/"false" (default true)
  def send_reminders(ctx, investor_kyc:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :send_reminders) if report

    unless enabled?("send_reminder")
      Rails.logger.debug { "[KycOnboardingAgent] Reminder sending disabled, skipping." }
      mark_step_skipped(report, :send_reminders, message: "Disabled") if report
      return true
    end

    expiry_types = %i[kyc_expired kyc_expiring_soon]
    expiry_issues = ctx[:issues][:field_issues].select { |i| expiry_types.include?(i[:type]) }

    if expiry_issues.empty?
      Rails.logger.debug { "[KycOnboardingAgent] No expiry issues for InvestorKyc ID=#{investor_kyc.id} — skipping reminder." }
      mark_step_skipped(report, :send_reminders, message: "No expiry issues to send") if report
      return true
    end

    # Guard: no active employees means no recipients — skip gracefully instead of
    # queuing a mail job that raises "No to email address" and retries forever.
    # Mirrors the same guard in trigger_aml_if_complete.
    if investor_kyc.entity&.employees&.active&.none?
      Rails.logger.warn { "[KycOnboardingAgent] No active employees to notify — skipping expiry reminder for InvestorKyc ID=#{investor_kyc.id}" }
      mark_step_skipped(report, :send_reminders, message: "No active employees to notify") if report
      return true
    end

    # Milestone dedup — send once per band ("60"/"30"/"15"/"expired"), and never
    # twice on the same calendar day (covers same-day band transitions).
    # generate_progress_reports runs before this step, so the report exists; the
    # find_by is a safety net for step-order changes.
    band = expiry_reminder_band(expiry_issues.first)
    report ||= SupportAgentReport.find_by(owner: investor_kyc, support_agent: support_agent)
    last_reminder = report&.json_fields&.dig("last_expiry_reminder") || {}
    if last_reminder["band"] == band || last_reminder["sent_on"] == Time.zone.today.iso8601
      Rails.logger.debug { "[KycOnboardingAgent] Expiry reminder already sent for band #{band} — skipping for InvestorKyc ID=#{investor_kyc.id}" }
      mark_step_skipped(report, :send_reminders, message: "Reminder already sent (milestone #{band})") if report
      return true
    end

    KycExpiryMailer.with(
      investor_kyc_id: investor_kyc.id,
      issues: expiry_issues,
      entity_id: support_agent.entity_id
    ).expiry_alert.deliver_later

    # Persist the sent marker so the next run (possibly months later) knows
    # which milestone was last notified.
    if report
      report.json_fields["last_expiry_reminder"] = { "band" => band, "sent_on" => Time.zone.today.iso8601 }
      # MySQL doesn't auto-detect JSON mutation — must mark changed explicitly
      report.json_fields_will_change!
      begin
        # save! so a validation failure can't silently drop the dedup marker —
        # a dropped marker quietly reopens the one-email-per-run spam this
        # cadence exists to prevent. Rescued so a persistence hiccup doesn't
        # fail the pipeline after the reminder is already queued.
        report.save!
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.error { "[KycOnboardingAgent] Failed to persist expiry reminder marker for report #{report.id}: #{e.message}" }
      end
    end

    mark_step_success(report, :send_reminders, message: "Reminder queued (milestone #{band})") if report

    Rails.logger.info { "[KycOnboardingAgent] Expiry alert queued for InvestorKyc ID=#{investor_kyc.id} (band #{band})" }
    true
  end

  # Parses the configured warning thresholds robustly. A present-but-blank
  # "expiry_warning_days" used to split to [] (truthy!), silently disabling all
  # warnings; non-numeric entries used to become 0 via to_i. Both now fall
  # back to the 60/30/15 defaults (blank) or are filtered out (garbage).
  #
  # @return [Array<Integer>] day thresholds, e.g. [60, 30, 15]
  def expiry_warning_thresholds
    raw = @support_agent.json_fields["expiry_warning_days"].to_s
    configured = raw.split(",").map(&:strip).grep(/\A\d+\z/).map(&:to_i)
    configured.presence || [60, 30, 15]
  end

  # Maps an expiry issue to its reminder milestone band: "expired" for lapsed
  # KYCs, otherwise the smallest crossed threshold (e.g. 40 days remaining with
  # thresholds 60/30/15 → band "60"; 10 days → band "15"). Used to send one
  # reminder per band instead of one per run.
  #
  # @param issue [Hash] an expiry issue from ctx[:issues][:field_issues]
  # @return [String] band label, e.g. "expired", "60", "15"
  def expiry_reminder_band(issue)
    return "expired" if issue[:type] == :kyc_expired

    days = issue[:days_remaining].to_i
    expiry_warning_thresholds.sort.find { |d| days <= d }.to_s
  end

  # Triggers AML workflow if KYC process is complete with no blocking issues.
  # Skips gracefully when AML is disabled, no active employee exists, or blocking issues remain.
  # Returns true in all branches so Trailblazer marks the operation as successful.
  def trigger_aml_if_complete(ctx, investor_kyc:, support_agent:, **)
    report = ctx[:support_agent_report]
    mark_step_running(report, :trigger_aml_if_complete) if report

    Rails.logger.debug { "[KycOnboardingAgent] AML decision inputs — agent toggle trigger_aml=#{support_agent.json_fields['trigger_aml'].inspect}, entity_setting.aml_enabled=#{investor_kyc.entity&.entity_setting&.aml_enabled.inspect}" }

    unless enabled?("trigger_aml")
      Rails.logger.debug { "[KycOnboardingAgent] AML triggering is disabled, skipping." }
      mark_step_skipped(report, :trigger_aml_if_complete, message: "Disabled") if report
      return true
    end

    # Guard: entity must have AML enabled (charged separately per entity).
    # Uses safe navigation because entity_setting may not exist for older entities.
    unless investor_kyc.entity&.entity_setting&.aml_enabled
      Rails.logger.debug { "[KycOnboardingAgent] AML not enabled for entity ID=#{investor_kyc.entity_id}, skipping AML trigger" }
      mark_step_skipped(report, :trigger_aml_if_complete, message: "AML not enabled for entity") if report
      return true
    end

    Rails.logger.debug { "[KycOnboardingAgent] Checking AML trigger condition for InvestorKyc ID=#{investor_kyc.id} for #{support_agent.id}" }

    # The AML requestor gets the job's progress alerts: the person who started this run, or — for a
    # scheduled run, which has no such person — the firm's first active employee.
    # entity is eager-loaded via targets; employees.active is a filtered query.
    employee = User.find_by(id: ctx[:user_id]) if ctx[:user_id].present?
    employee ||= investor_kyc.entity&.employees&.active&.first
    if employee.nil?
      Rails.logger.warn { "[KycOnboardingAgent] No active employee found for entity — skipping AML trigger for InvestorKyc ID=#{investor_kyc.id}" }
      report.json_fields["aml_report"] << { message: "Not triggered - no active entity employee found", type: "skipped" }
      report.save
      mark_step_skipped(report, :trigger_aml_if_complete, message: "No active employee") if report
      return true
    end

    if ctx[:issues][:field_issues].none? { |i| i[:severity] == :blocking } && ctx[:issues][:document_issues].none? { |i| i[:severity] == :blocking }
      # Each AML call is paid: skip it when this KYC was already screened with the same details
      skip_reason = aml_skip_reason(investor_kyc)
      if skip_reason
        Rails.logger.info { "[KycOnboardingAgent] AML not re-run for InvestorKyc ID=#{investor_kyc.id}: #{skip_reason}" }
        report.json_fields["aml_report"] << { message: skip_reason, type: "skipped" }
        report.save
        mark_step_skipped(report, :trigger_aml_if_complete, message: skip_reason) if report
        return true
      end

      Rails.logger.info { "[KycOnboardingAgent] KYC complete with no blocking issues, triggering AML check for InvestorKyc ID=#{investor_kyc.id}" }
      GenerateAmlReportJob.perform_later(investor_kyc.id, employee.id)
      # "aml_report" uses a string key to match generate_progress_reports, which stringifies
      # ctx[:issues] keys before merging into json_fields (ensuring DB/in-memory consistency).
      report.json_fields["aml_report"] << { message: "Triggered", triggered_at: Time.current, type: "completed" }
      report.save
      mark_step_success(report, :trigger_aml_if_complete, message: "AML triggered") if report
    else
      report.json_fields["aml_report"] << { message: "Not triggered - KYC incomplete or blocking issues present", type: "skipped" }
      report.save
      Rails.logger.info { "[KycOnboardingAgent] KYC not complete or has blocking issues, skipping AML trigger for InvestorKyc ID=#{investor_kyc.id}" }
      mark_step_skipped(report, :trigger_aml_if_complete, message: "Blocking issues present") if report
    end

    true
  end

  # Collects document labels that should be validated from the setup table.
  # Reads doc_verification_rules across all form types (and the "standard"
  # section), returning entries where validate is true or absent (default on).
  #
  # @return [Array<Hash>] [{ doc_label:, validation_prompt: }]
  def validity_rules_from_setup
    rules = @support_agent.json_fields["doc_verification_rules"]
    return [] unless rules.is_a?(Hash)

    rules.each_value.flat_map do |entries|
      next [] unless entries.is_a?(Array)

      entries.filter_map do |entry|
        doc_label = entry["doc_label"].to_s.strip
        next if doc_label.blank?

        validate = entry.fetch("validate", true)
        next unless [true, "true"].include?(validate)

        { doc_label: doc_label, validation_prompt: entry["validation_prompt"].to_s.strip.presence }
      end
    end.uniq { |r| r[:doc_label] }
  end

  # Sends a single document to the LLM for label validation.
  # Uses the custom validation_prompt if provided, otherwise the generic prompt.
  #
  # @param ctx [Hash] execution context with :issues
  # @param llm [RubyLLM::Client] language model instance
  # @param doc [Document] the uploaded document to validate
  # @param custom_prompt [String, nil] optional custom validation prompt from setup
  def validate_single_document(ctx, llm, doc, custom_prompt)
    label = doc.name
    prompt = if custom_prompt
               <<~PROMPT
                 The document is labeled as "#{label}".
                 #{custom_prompt}
                 Reply strictly in JSON with the format:
                 {"matches": true/false, "explanation": "<short reason>"}
               PROMPT
             else
               format(DEFAULT_VALIDITY_PROMPT, label: label)
             end

    file_url = doc.file.url
    Rails.logger.info { "[KycOnboardingAgent][DocValidity] Sending to LLM — doc=#{label}, file_url=#{file_url}" }
    Rails.logger.info { "[KycOnboardingAgent][DocValidity] Prompt:\n#{prompt}" }

    raw = llm.ask(prompt, with: [file_url])
    content = raw.is_a?(RubyLLM::Message) ? raw.content : raw.to_s

    Rails.logger.info { "[KycOnboardingAgent][DocValidity] LLM response for #{label}: #{content}" }

    content = content.sub(/\A```(?:json)?/i, "").sub(/```$/, "").strip
    result = JSON.parse(content)

    if result["matches"]
      ctx[:issues][:document_issues] << { type: :info, name: doc.name, message: "Valid #{label}", severity: :success, step: :document_validity }
      Rails.logger.info { "[KycOnboardingAgent][DocValidity] PASS — #{label}" }
    else
      ctx[:issues][:document_issues] << { type: :mismatched_document, name: doc.name, message: "Invalid #{label}", severity: :blocking, explanation: result["explanation"], step: :document_validity }
      Rails.logger.info { "[KycOnboardingAgent][DocValidity] FAIL — #{label}, explanation=#{result['explanation']}" }
    end
  rescue JSON::ParserError
    # Keep the reply's text, not the RubyLLM::Message: that object's to_json recurses without end,
    # so saving the report raised SystemStackError and the whole run died without a report
    ctx[:issues][:document_issues] << { type: :llm_parse_error, name: doc.name, message: "Could not ascertain #{label}", severity: :warning,
                                        raw: content.to_s.truncate(500), step: :document_validity }
    Rails.logger.warn("[KycOnboardingAgent] LLM parse error for document #{label}, raw=#{raw.inspect}")
  rescue Faraday::Error, RubyLLM::ConnectionError => e # RubyLLM 2.2 wraps its own network failures
    ctx[:issues][:document_issues] << { type: :document_unavailable, name: doc.name, message: "Document file not accessible (#{e.class})", severity: :warning, step: :document_validity }
    Rails.logger.warn("[KycOnboardingAgent] Document file unavailable for #{label}: #{e.message.lines.first.chomp}")
  rescue Errno::ENOENT => e
    ctx[:issues][:document_issues] << { type: :document_unavailable, name: doc.name, message: "Document file not accessible locally (#{e.class})", severity: :warning, step: :document_validity }
    Rails.logger.warn("[KycOnboardingAgent] Document file not found on filesystem for #{label}: #{e.message.lines.first.chomp}")
  end

  # Why the AML check must not run again for this KYC, or nil when it must run. It runs when:
  # never screened; the screened name, PAN or birth year differ from the KYC's today; an
  # additional AML name has no report; or the last screening is older than aml_recheck_days.
  # A manual AML decision is never overridden.
  #
  # Example: screened as "Rajesh Kumar" on Aug 19, 2026 → today "AML already run on 19/08/2026 —
  # status: No Match"; after the name is corrected to "Rajesh K Kumar" → nil (screen again).
  #
  # @param investor_kyc [InvestorKyc]
  # @return [String, nil]
  def aml_skip_reason(investor_kyc)
    # A person decided the AML status: never replace it automatically
    return "AML status was set manually" if investor_kyc.aml_manual_override

    # The KYC's own screening (additional names are stored with a custom_name)
    main = investor_kyc.aml_reports.where(custom_name: [nil, ""]).order(:id).last
    return nil if main.nil? || main.request_data.blank? || !main.request_data.is_a?(Hash)

    # What was sent the last time (request_data is keyed by the time of each request)
    screened_at_key, last_body = main.request_data.max_by { |time, _| Time.zone.parse(time.to_s) || Time.zone.at(0) }
    # Stored bodies are JSON strings (the request is serialised before it is recorded); a body
    # that cannot be read means "unknown", so screen again rather than guess
    # (one level on MySQL; the SQLite JSON column wraps it once more), so unwrap until it is a Hash
    begin
      3.times { last_body = JSON.parse(last_body) if last_body.is_a?(String) }
    rescue JSON::ParserError
      last_body = nil
    end
    return nil unless last_body.is_a?(Hash)

    filters = last_body.dig("data", "filters").to_h

    # Name changed since then
    return nil unless last_body.dig("data", "search_term").to_s.strip.casecmp?(investor_kyc.full_name.to_s.strip)

    # PAN changed (a PAN in the wrong format is screened as no PAN, exactly as the service does)
    pan = investor_kyc.PAN.to_s
    pan = "" unless AML_PAN_FORMAT.match?(pan.upcase)
    return nil unless filters["pan_number"].to_s.casecmp?(pan)

    # Birth year changed (the service sends "1900" when there is no birth date)
    birth_year = investor_kyc.birth_date.present? ? investor_kyc.birth_date.year.to_s : "1900"
    return nil if filters.key?("birth_year") && filters["birth_year"].to_s != birth_year

    # An additional AML name (custom field "Name:PAN:DOB, ...") that was never screened
    additional_names = investor_kyc.custom_fields&.[]("additional_aml_report_attributes").to_s.split(",")
                                   .map { |entry| entry.split(":").first.to_s.strip.squeeze(" ") }.compact_blank
    # (array difference, so duplicate rows do not matter)
    screened_names = investor_kyc.aml_reports.where(custom_name: additional_names).pluck(:custom_name)
    return nil if (additional_names - screened_names).any?

    # Optional periodic re-screen: agent setting aml_recheck_days (blank = never)
    screened_at = Time.zone.parse(screened_at_key.to_s) || main.updated_at
    recheck_days = @support_agent.json_fields["aml_recheck_days"].to_s.strip
    return nil if recheck_days.match?(/\A\d+\z/) && recheck_days.to_i.positive? && screened_at < recheck_days.to_i.days.ago

    "AML already run on #{I18n.l(screened_at.to_date)} — status: #{investor_kyc.aml_status.presence&.humanize || 'Pending'}"
  end
end
