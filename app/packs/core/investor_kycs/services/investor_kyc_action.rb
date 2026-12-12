class InvestorKycAction < Trailblazer::Operation
  # Columns whose change is bookkeeping (status, verification and AI/AML results, timestamps), not
  # the KYC's details: changing only these after "Review KYC" does not move the journey back to it.
  # Worked examples E12 — openspec/changes/investor-kyc-journey/design.md#worked-examples
  JOURNEY_BOOKKEEPING_COLUMNS = %w[
    submission_status completed_by_investor verified verified_by_id submitted_at link_sent_at reminder_sent
    reminder_sent_date send_kyc_form_to_user pan_verified pan_verification_status pan_verification_response
    bank_verified bank_verification_status bank_verification_response aml_status aml_manual_override
    aml_override_reason doc_question_answers all_docs_valid docs_completed investor_user_updated_at
    notification_msg document_folder_id type investor_name updated_at created_at
  ].freeze

  def save(ctx, investor_kyc:, **)
    # Taken before anything changes, so sign-offs given before this save are reset if it moves the journey back
    ctx[:journey_started_at] = Time.current
    # We get this param validate to decide whether to validate or not, if the investor is doing an interim save validate is false, and he will complete the form later.
    validate = ctx[:validate].nil? ? ctx[:investor_user] : ctx[:validate]
    # If the KYC is verified, then its also completed by the investor
    investor_kyc.completed_by_investor = investor_kyc.verified if investor_kyc.verified
    # If a fund user explicitly flips completed_by_investor from true -> false, unlock the KYC for the investor again.
    # (Avoid forcing draft_saved on normal edits where completed_by_investor was already false.)
    if !ctx[:investor_user] && investor_kyc.completed_by_investor_was && !investor_kyc.completed_by_investor
      investor_kyc.submission_status = "draft_saved"
      investor_kyc.submitted_at = nil
    end
    # And the reverse: a fund user ticking "I confirm … complete" on a KYC they filled in marks it
    # submitted (until now the tick was reset by sync_boolean_fields_from_status and thrown away).
    # Worked examples H9 — openspec/changes/investor-kyc-journey/design.md#worked-examples
    if !ctx[:investor_user] && !investor_kyc.completed_by_investor_was && investor_kyc.completed_by_investor &&
       !(investor_kyc.submission_completed? || investor_kyc.submission_verified?)
      investor_kyc.submission_status = "completed"
      investor_kyc.submitted_at = Time.current
    end
    # A fund user's save skips validation (so a partial KYC can be saved), which skipped the custom field rules
    # too - on the form, the import and the API alike. Check the filled-in values here (format, pattern, range,
    # length, unique; not "required"). Only when a custom field value changed: Verify and the status actions save
    # through here too, and an older value must not block them. An investor's Save Draft is left alone - their
    # Submit runs full validation.
    # KYC-X3 (form), IMP-X2 (import) - features/kyc/kyc_custom_field_rules.feature, form_custom_field_validations.feature
    return false if !validate && !ctx[:investor_user] && !custom_field_values_valid?(investor_kyc)
    # D-K — a save without full validation (fund staff, imports, bulk actions, the API) may not move the KYC to
    # Submitted or Verified while required details are missing: Mark as Submitted, Submit on the form, Verify,
    # Bulk Verify and an API `verified` all come through here. (A validated save is refused by valid? anyway.)
    # DK-1..DK-4 — features/kyc/kyc_complete_before_submit.feature
    return refuse_incomplete_status_change(ctx, investor_kyc) if !validate && entering_submitted_or_verified?(investor_kyc)

    investor_kyc.save(validate:)
  end

  # Does this save move the KYC to Submitted (from a not-yet-sent status) or to Verified? UnVerify (verified →
  # completed) and saves that keep the status are not a step forward, so they are never blocked (DK-5).
  def entering_submitted_or_verified?(investor_kyc)
    return false unless investor_kyc.will_save_change_to_submission_status?

    from = investor_kyc.submission_status_in_database
    case investor_kyc.submission_status
    when "verified" then true
    when "completed" then %w[completed verified].exclude?(from)
    else false
    end
  end

  # Fails the save when required details are missing, naming them; true (go ahead) when nothing is missing.
  # The list is kept in ctx so handle_errors reports it instead of re-running full validation (format errors of old
  # values would then crowd out what actually blocks).
  def refuse_incomplete_status_change(ctx, investor_kyc)
    missing = investor_kyc.missing_required_details
    return investor_kyc.save(validate: false) if missing.empty?

    ctx[:missing_required_details] = missing
    investor_kyc.errors.add(:base, self.class.incomplete_message(missing))
    false
  end

  # "Complete the form first — 2 required details are missing: Address, PAN"
  def self.incomplete_message(missing)
    count = missing.size
    "Complete the form first — #{count} required #{'detail'.pluralize(count)} #{count == 1 ? 'is' : 'are'} missing: " \
      "#{missing.join(', ')}"
  end

  # True unless a changed custom field value breaks its rule (the errors are left on the KYC for the form to show).
  # Counts only the errors this check adds: the KYC may already carry others from an earlier valid? (the doc-first
  # shell does), which a save without validation ignores
  def custom_field_values_valid?(investor_kyc)
    return true if investor_kyc.json_fields.to_h == investor_kyc.json_fields_in_database.to_h

    errors_before = investor_kyc.errors.size
    investor_kyc.check_custom_field_formats
    investor_kyc.errors.size == errors_before
  end

  # Last step of create and update: tells the KYC's journey what this save did (a no-op without a
  # journey, and never fails the save). Moves back with the reason when the save undid something —
  # unverified (single or bulk), marked incomplete, or details edited after "Review KYC" — and
  # otherwise just re-checks (submitted, verified, imported, ...), so open pages update.
  # Worked examples H4, E11, E12, E16, E17 — openspec/changes/investor-kyc-journey/design.md#worked-examples
  def journey_hook(ctx, investor_kyc:, **)
    return true if investor_kyc.destroyed?

    changes = investor_kyc.saved_changes
    from_status, to_status = changes["submission_status"]
    actor = journey_actor
    started_at = ctx[:journey_started_at] || Time.current
    if from_status == "verified"
      # E10 — a bank change unverified the KYC in this save (BankDetailChangeGuard): say why the journey moved back
      note = investor_kyc.bank_change_in_last_save? ? "Bank details changed" : "Unverified"
      investor_kyc.journey_undo_evaluate(note:, started_at:, actor:)
    elsif %w[completed verified].include?(from_status) && %w[draft_saved link_sent not_sent].include?(to_status)
      investor_kyc.journey_undo_evaluate(note: "Marked incomplete", started_at:, actor:)
    elsif (changes.keys - JOURNEY_BOOKKEEPING_COLUMNS).any? && !investor_kyc.previously_new_record?
      # Shared with Document Checks' field writes (InvestorKycConcern#journey_details_changed!)
      investor_kyc.journey_details_changed!(actor:, started_at:)
    else
      investor_kyc.journey_progress!(actor:)
    end
    true
  end

  def handle_errors(ctx, investor_kyc:, **)
    # D-K — refused for missing details: report exactly those (valid? would clear the message and add format errors)
    if ctx[:missing_required_details].present?
      ctx[:errors] = self.class.incomplete_message(ctx[:missing_required_details])
      investor_kyc.errors.add(:base, ctx[:errors]) unless investor_kyc.errors.added?(:base, ctx[:errors])
      return false
    end

    unless investor_kyc.valid?
      ctx[:errors] = investor_kyc.errors.full_messages.join(", ")
      Rails.logger.error("Investor KYC errors: #{investor_kyc.errors.full_messages}")
    end
    investor_kyc.valid?
  end

  def fix_folder_paths(_ctx, investor_kyc:, **)
    document_folder = investor_kyc.document_folder
    parent_folder = document_folder.parent
    parent_folder.name = "KYC-#{investor_kyc.id}"
    path_parts = investor_kyc.folder_path.split("/")
    parent_folder.full_path = path_parts[0...-1].join("/")
    document_folder.owner = investor_kyc
    document_folder.save!
    parent_folder.save!
  end

  def validate_bank(_ctx, investor_kyc:, **)
    investor_kyc.validate_bank unless investor_kyc.destroyed?
    true
  end

  def validate_pan_card(_ctx, investor_kyc:, **)
    investor_kyc.validate_pan_card unless investor_kyc.destroyed?
    true
  end

  def enable_kyc(_ctx, investor_kyc:, **)
    investor_kyc.enable_kyc
    true
  end

  def send_kyc_form_on_create(_ctx, investor_kyc:, investor_user:, **)
    SendKycFormJob.perform_later(investor_kyc.id) if investor_kyc.send_kyc_form_to_user && !investor_user
    true
  end

  def send_kyc_form(_ctx, investor_kyc:, investor_user:, **)
    SendKycFormJob.perform_later(investor_kyc.id) if investor_kyc.saved_change_to_send_kyc_form_to_user? && investor_kyc.send_kyc_form_to_user && !investor_user
    true
  end

  # The signed-in user behind this request (audited's own lookup), nil in jobs and imports
  def journey_actor
    ::Audited.store[:audited_user] || ::Audited.store[:current_user].try(:call)
  rescue StandardError
    nil
  end

  # A final submit is also an update, so it used to fire both this and the controller's own
  # submission notification - two emails and two in-app notifications for one investor action.
  # The submission is the more specific event, so it wins outright. ctx[:submitted] is set only
  # by InvestorKycsController#update, so a create or an interim save still takes the generic path.
  # Deliberately not folded into the investor_user && validate guard below: the submission
  # notification never depended on who was acting, only on the status transition.
  def updated_notification(ctx, investor_kyc:, investor_user:, **)
    # reload the kyc in case it was changed from individual to non individual or visa versa
    validate = ctx[:validate].nil? ? ctx[:investor_user] : ctx[:validate]
    investor_kyc = InvestorKyc.find(investor_kyc.id)
    if ctx[:submitted]
      investor_kyc.submitted_notification
    elsif investor_user && validate
      investor_kyc.updated_notification
    end
    true
  end
end
