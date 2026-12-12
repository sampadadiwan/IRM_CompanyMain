class ImportInvestorKyc < ImportUtil
  STANDARD_HEADERS = ["Stakeholder", "Investing Entity", "Pan/Tax Id", "Address", "Correspondence Address", "Kyc Type", "Date Of Birth", "Bank Name", "Branch Name", "Bank Account Number", "Account Type", "Ifsc Code", "Aba Routing Number", "Verified", "Update Only", "Send Kyc Form To User", "Investor Signatory Emails", "Agreement Committed Amount", "Agreement Unit Type", "Form Tag"].freeze
  # add them as standard fields above

  # A number cell as the import hands it over: every cell is text by now (sanitize_cell), so the number 21000021
  # arrives as "21000021" or "21000021.0"
  EXCEL_NUMBER = /\A(\d{1,9})(?:\.0+)?\z/

  def standard_headers
    STANDARD_HEADERS
  end

  # kyc-aba-routing-number — US only, so an India sheet (or an older US one) without the column still imports
  def optional_standard_headers
    ["Aba Routing Number"]
  end

  def get_form_types(import_upload)
    @get_form_types ||= import_upload.entity.form_types.where(name: %w[IndividualKyc NonIndividualKyc]).index_by { |ft| "#{ft.name}-#{ft.tag}" }
  end

  def save_row(user_data, import_upload, custom_field_headers, _ctx)
    Rails.logger.debug user_data
    get_form_types(import_upload)

    saved = true
    full_name = user_data["Investing Entity"]
    update_only = user_data["Update Only"]
    # TODO: "Pan/Tax Id" is the unique identifier for Indian jurisdictions (SEBI, GIFT).
    # Non-Indian jurisdictions (e.g. US) may use a different column (e.g. SSN / Tax ID).
    # When adding multi-jurisdiction support, make the identifier column configurable at the
    # KYC configuration level (not on FormType, which is shared across models).
    pan = user_data["Pan/Tax Id"]&.strip

    investor = import_upload.entity.investors.where(investor_name: user_data["Stakeholder"]).first
    raise "Stakeholder not found: #{user_data['Stakeholder']}" unless investor

    investor_kyc = InvestorKyc.where(investor_id: investor.id, PAN: pan,
                                     entity_id: import_upload.entity_id, full_name:).first

    # Update Only
    # 1. Kyc found - update
    # 2. Kyc not found but there is a kyc with a blank full name or nil full name in the DB - update
    if update_only == "Yes"
      # If kyc is not there, then we need to find one with no full_name and no PAN
      investor_kyc ||= InvestorKyc.where(investor_id: investor.id, PAN: [pan, nil, ""],
                                         entity_id: import_upload.entity_id, full_name: [full_name, nil, ""]).first

      if investor_kyc.present?
        # Update only, and we have a pre-existing KYC
        investor_kyc.import_upload_id = import_upload.id
        saved = save_kyc(import_upload, investor_kyc, investor, user_data, custom_field_headers)
      else
        # Kyc not found but there is a kyc with a blank full name or nil full name in the DB - update
        # Update only, but we dont have a pre-existing KYC
        raise "Skipping: no KYC found to update for #{investor.investor_name} (#{full_name.presence || 'no name'}, PAN #{pan.presence || 'blank'})"
      end
    elsif investor_kyc.nil?
      investor_kyc = InvestorKyc.new(entity_id: import_upload.entity_id, import_upload_id: import_upload.id)
      saved = save_kyc(import_upload, investor_kyc, investor, user_data, custom_field_headers)
      # No update, and we dont have a pre-existing KYC
    else
      # No update, but we have a pre-existing KYC
      raise "Skipping: a KYC already exists for #{investor.investor_name} (#{full_name.presence || 'no name'}, PAN #{pan.presence || 'blank'}). Set Update Only to Yes to update it"
    end

    saved
  end

  def save_kyc(import_upload, investor_kyc, investor, user_data, custom_field_headers)
    # A new KYC defaults to Individual; an Update Only row with a blank Kyc Type keeps the KYC's own type (it is
    # frozen once saved, so defaulting would refuse every blank row on a Non Individual KYC)
    kyc_type = user_data["Kyc Type"].presence || (investor_kyc.persisted? ? investor_kyc.kyc_type_before_type_cast : nil) || "Individual"
    # Ignore the case
    kyc_type = kyc_type.split.map(&:capitalize).join(" ")
    # Check for valid kyc type
    raise "Kyc Type '#{kyc_type}' is not valid. Use 'Individual' or 'Non Individual'" unless ["Individual", "Non Individual"].include?(kyc_type)

    # Determine the form type for the row being processed. An Update Only row with a blank Form Tag
    # keeps the KYC's own form (E-FT2); a new KYC gets the tagged form, else the only / Default one (H-FT2)
    form_type = get_form_type(import_upload, user_data, form_type_name: "#{kyc_type.delete(' ').strip}Kyc",
                                                        current: (investor_kyc.form_type if investor_kyc.persisted?))

    # A blank Form Tag on an existing KYC always means its own form - also one get_form_type does not keep (an older
    # shared InvestorKyc form, or the other type's): the form is frozen, so it is never "moved" to a Default one
    form_type = investor_kyc.form_type if investor_kyc.persisted? && investor_kyc.form_type.present? && user_data["Form Tag"].blank?

    # The KYC type and form are frozen once the KYC is saved (InvestorKyc#refuse_kyc_type_or_form_change): say so on
    # the row, naming what it asked for, rather than a bare "not saved"
    refuse_frozen_type_or_form_change(investor_kyc, kyc_type, form_type) if investor_kyc.persisted?

    verified = %w[yes true].include?(user_data["Verified"]&.downcase)
    send_kyc_form_to_user = %w[yes true].include?(user_data["Send Kyc Form To User"]&.downcase)
    # Keep submission_status consistent with verified so sync_boolean_fields_from_status
    # does not overwrite the verified flag after save.
    submission_status = if verified
                          "verified"
                        elsif investor_kyc.persisted?
                          investor_kyc.submission_status
                        else
                          "not_sent"
                        end
    completed_by_investor = verified || investor_kyc.completed_by_investor
    # DK-6 — what a Verified KYC already lacks, before this row: only details the row itself blanks refuse it, so an
    # older KYC verified before the rule can still be updated
    was_verified = investor_kyc.persisted? && investor_kyc.submission_verified?
    missing_before = was_verified ? investor_kyc.missing_required_details : []

    investor_kyc.assign_attributes(investor:, PAN: user_data["Pan/Tax Id"],
                                   agreement_committed_amount: user_data["Agreement Committed Amount"],
                                   agreement_unit_type: user_data["Agreement Unit Type"],
                                   full_name: user_data["Investing Entity"],
                                   address: user_data["Address"],
                                   corr_address: user_data["Correspondence Address"],
                                   birth_date: user_data["Date Of Birth"],
                                   kyc_type:,
                                   esign_emails: user_data["Investor Signatory Emails"],
                                   bank_name: user_data["Bank Name"],
                                   bank_branch: user_data["Branch Name"],
                                   bank_account_number: user_data["Bank Account Number"]&.to_s,
                                   bank_account_type: user_data["Account Type"],
                                   ifsc_code: user_data["Ifsc Code"],
                                   verified:, completed_by_investor:, submission_status:,
                                   form_type:, send_kyc_form_to_user:)

    # Form Tag is optional, so we remove it from the custom_field_headers, so it does not get saved as a custom field
    custom_field_headers.delete("Form Tag")
    setup_custom_fields(user_data, investor_kyc, custom_field_headers, form_type:)
    assign_aba_routing_number(investor_kyc, user_data)
    # M14 E8, E17 — the importing user is the maker (Current.user, restored by ApplicationJob); source "import"
    investor_kyc.bank_change_actor = import_upload.user
    investor_kyc.bank_change_source = "import"
    # Phase 6 — the marked payout keys, read once per form type for the whole import (not once per row)
    investor_kyc.bank_change_payout_keys_cache = (@payout_keys_cache ||= {})
    # M14 E41 — Verified = Yes from the maker of this KYC's awaiting bank change verifies nothing while another
    # approver could (the same rule as the Verify button); H11 — the only approver's row is recorded as such
    if verified && investor_kyc.persisted?
      policy = InvestorKycPolicy.new(import_upload.user, investor_kyc)
      blocked = policy.bank_change_maker_blocked?
      investor_kyc.assign_attributes(verified: false, submission_status: investor_kyc.submission_status_in_database) if blocked
      investor_kyc.bank_change_only_approver = policy.bank_change_only_approver?
    end

    # DK-6 (D-K) — the screen locks a Verified KYC, but an Update Only row assigns every column, blank cells included:
    # it may not leave a Verified KYC without a required detail it had
    if was_verified
      blanked = investor_kyc.missing_required_details - missing_before
      raise "Skipping: #{investor.investor_name}'s KYC is Verified - this row would leave #{blanked.join(', ')} blank" if blanked.any?
    end

    # DK-4 (D-K) — Verified = Yes on a KYC with required details missing: the row's details are saved, but the status
    # stays as it was (a KYC cannot be Submitted or Verified while incomplete); the row says what is missing
    not_verified_for = []
    if investor_kyc.submission_status == "verified" && !was_verified
      not_verified_for = investor_kyc.missing_required_details
      if not_verified_for.any?
        investor_kyc.assign_attributes(verified: false, completed_by_investor: investor_kyc.completed_by_investor_in_database || false,
                                       submission_status: investor_kyc.persisted? ? investor_kyc.submission_status_in_database : "not_sent")
      end
    end

    # The filled-in custom field values are checked by the save step (InvestorKycAction#save), though the KYC
    # saves without validation - a failing row reports its message below (IMP-X2)
    result = if investor_kyc.new_record?
               InvestorKycCreate.call(investor_kyc:, investor_user: false)
             else
               InvestorKycUpdate.call(investor_kyc:, investor_user: false)
             end

    raise result[:errors] unless result.success?

    # M14 E40, E41, E63 — the row asked to verify, but a bank change in it (or an earlier one by this importer) left
    # the KYC unverified: the row is saved and says what to do next
    if not_verified_for.any?
      warn_row("Not verified — required details missing: #{not_verified_for.join(', ')}. Fill them in, then verify the KYC")
    elsif verified && !investor_kyc.verified
      warn_row("Bank details changed — the KYC was left unverified for another approver to verify")
    end

    result.success?
  end

  private

  # kyc-aba-routing-number — only on US deployments, and only when the sheet has the column (a sheet without it never
  # blanks a stored number). Excel turns 021000021 into the number 21000021: put the leading zeros back. A short
  # typo padded this way still has to pass the check digit, so it is refused, not stored.
  def assign_aba_routing_number(investor_kyc, user_data)
    return unless InvestorKyc.aba_routing_enabled? && user_data.key?("Aba Routing Number")

    # Step 1: the cell as text ("" for an empty cell, which clears the number)
    value = user_data["Aba Routing Number"].to_s
    # Step 2: a digits-only cell gets its dropped leading zeros back; "021-000-021" is left for the model to normalize
    digits = value[EXCEL_NUMBER, 1]
    investor_kyc.aba_routing_number = digits ? digits.rjust(9, "0") : value
  end

  # An Update Only row may not move a KYC to another KYC type or form: both are picked once, when the KYC is created
  def refuse_frozen_type_or_form_change(investor_kyc, kyc_type, form_type)
    current_type = investor_kyc.kyc_type_before_type_cast
    raise "Kyc Type cannot be changed once the KYC is saved: it is #{current_type}, the row says #{kyc_type}" if current_type.present? && current_type != kyc_type

    current_form = investor_kyc.form_type
    return if current_form.nil? || form_type.nil? || current_form.id == form_type.id

    raise "Form Tag cannot be changed once the KYC is saved: it is on #{current_form.tag.presence || current_form.name}, the row says #{form_type.tag}"
  end
end
