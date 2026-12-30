class ImportCapitalCommitment < ImportUtil
  STANDARD_HEADERS = ["Stakeholder", "Fund", "Folio Currency", "Committed Amount (Folio Currency)", "Committed Amount (Fund Currency)", "Fund Close", "Notes", "Folio No", "Unit Type", "Commitment Date", "Onboarding Completed", "From Currency", "To Currency", "Exchange Rate", "As Of", "Kyc Investing Entity", "Investor Signatory Emails", "Update Only", "Form Tag"].freeze

  # Columns the template offers but does not demand. They are NOT in STANDARD_HEADERS on
  # purpose: validate_headers and the browser-side preview (xlsx_preview_controller) treat
  # every standard header as required, so listing "Feeder Fund" there would reject every
  # sheet built from an older template. Listing it here keeps it out of custom_field_headers
  # instead, so it never leaks into the form type as a custom field.
  FEEDER_FUND_HEADER = "Feeder Fund".freeze
  OPTIONAL_HEADERS = [FEEDER_FUND_HEADER].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  def ignore_headers
    OPTIONAL_HEADERS
  end

  def save_row(user_data, import_upload, custom_field_headers, _ctx)
    Rails.logger.debug { "Processing capital_commitment #{user_data}" }

    # Get the Fund
    fund = import_upload.entity.funds.where(name: user_data["Fund"]).first
    raise "Fund not found: #{user_data['Fund']}" unless fund

    investor = import_upload.entity.investors.where(investor_name: user_data["Stakeholder"]).first
    raise "Stakeholder not found: #{user_data['Stakeholder']}" unless investor

    update_only = user_data["Update Only"]
    folio_id, _, _, folio_currency, = get_params(user_data)
    capital_commitment = CapitalCommitment.where(entity_id: import_upload.entity_id, folio_id:, fund_id: fund.id, investor_id: investor.id).first

    if update_only == "Yes"
      # A blank Folio No only means "assign one" when creating (auto_folio_id funds); an update must name the folio
      raise "Folio No is required for Update Only rows" if folio_id.blank?

      if capital_commitment.present?
        # Update only, and we have a pre-existing capital_commitment
        save_kyc(fund, capital_commitment, import_upload, investor, user_data, custom_field_headers)
      else
        # Update only, but we dont have a pre-existing capital_commitment
        raise "Capital Commitment not found for folio #{folio_id} in fund #{fund.name} - Update Only rows must match an existing commitment"
      end
    elsif capital_commitment.nil?
      capital_commitment = CapitalCommitment.new(entity_id: import_upload.entity_id, folio_id:, fund:, folio_currency:)
      capital_commitment.orig_folio_committed_amount = user_data["Committed Amount (Folio Currency)"].to_d
      # This could be blank, in which case it will be converted from the folio currency to the fund currency
      capital_commitment.orig_committed_amount = user_data["Committed Amount (Fund Currency)"].to_d
      # Save the capital commitment
      save_kyc(fund, capital_commitment, import_upload, investor, user_data, custom_field_headers)
    # No update, and we dont have a pre-existing capital_commitment
    else
      # No update, but we have a pre-existing capital_commitment
      raise "Capital Commitment already exists for folio #{folio_id} in fund #{fund.name}. Set Update Only to Yes to update it"
    end
    true
  end

  def save_kyc(fund, capital_commitment, import_upload, investor, user_data, custom_field_headers)
    _, unit_type, commitment_date, _, onboarding_completed = get_params(user_data)

    capital_commitment.assign_attributes(fund_close: user_data["Fund Close"], commitment_date:,
                                         onboarding_completed:, imported: true, investor:,
                                         investor_name: investor.investor_name, unit_type:,
                                         import_upload_id: import_upload.id, notes: user_data["Notes"],
                                         esign_emails: user_data["Investor Signatory Emails"])
    capital_commitment.assign_attributes(feeder_fund_attributes(user_data, import_upload))

    # Ensure KYC is set for the capital commitment
    get_kyc(user_data, investor, fund, capital_commitment)
    # Get the form type for the capital commitment. An Update Only row with a blank Form Tag keeps the
    # commitment's own form (E-FT1); a new one gets the tagged form, else the only / Default one (H-FT1)
    form_type = get_form_type(import_upload, user_data, current: (capital_commitment.form_type if capital_commitment.persisted?))
    # Put the commitment on that form. Without this the before_save fallback (WithCustomField#setup_form_type)
    # picked the entity's LATEST commitment form, so a row read against Default could be saved on e.g. Fund VII
    capital_commitment.form_type = form_type
    # Setup custom fields
    setup_custom_fields(user_data, capital_commitment, custom_field_headers, form_type:)
    # Setup exchange rate if foreign currency
    setup_exchange_rate(capital_commitment, user_data) if capital_commitment.foreign_currency?

    result = if capital_commitment.new_record?
               CapitalCommitmentCreate.call(capital_commitment:, import_upload:)
             else
               CapitalCommitmentUpdate.call(capital_commitment:, import_upload:)
             end

    unless result.success?
      Rails.logger.debug { "CapitalCommitment import result: #{result[:errors]}" }
      raise result[:errors]
    end

    result.success?
  end

  def get_kyc(user_data, investor, fund, capital_commitment)
    kyc_full_name = user_data["Kyc Investing Entity"]
    if kyc_full_name.present?
      kyc = fund.entity.investor_kycs.where(investor_id: investor.id, full_name: kyc_full_name).last
      raise "KYC not found for #{investor.investor_name}: #{kyc_full_name}" unless kyc
    else
      # Among those on the fund's KYC form, if it has one
      kyc = fund.kycs_on_our_form(fund.entity.investor_kycs.where(investor_id: investor.id)).last
    end

    if kyc
      capital_commitment.investor_kyc = kyc
      # Default the esign emails to the kyc esign emails
      capital_commitment.esign_emails ||= kyc.esign_emails
    end
  end

  def get_params(user_data)
    folio_id = user_data["Folio No"].presence
    unit_type = user_data["Unit Type"].presence
    commitment_date = parse_date_cell(user_data, "Commitment Date")
    folio_currency = user_data["Folio Currency"].presence
    onboarding_completed = user_data["Onboarding Completed"] == "Yes"

    [folio_id, unit_type, commitment_date, folio_currency, onboarding_completed]
  end

  # "Feeder Fund" is optional, so a sheet that does not carry the column at all must leave the
  # commitment's feeder fund alone - an Update Only row from an older template would otherwise
  # silently unlink a commitment that was tied to a feeder fund on the form. A column that IS
  # present but blank still clears it: that is how a row says "this one is not from a feeder fund".
  def feeder_fund_attributes(user_data, import_upload)
    return {} unless user_data.key?(FEEDER_FUND_HEADER)

    feeder_fund_name = user_data[FEEDER_FUND_HEADER].presence
    return { feeder_fund_id: nil, is_feeder_fund: false } if feeder_fund_name.nil?

    feeder_fund = import_upload.entity.funds.where(name: feeder_fund_name).first
    raise "Feeder Fund not found: #{feeder_fund_name}" unless feeder_fund

    { feeder_fund_id: feeder_fund.id, is_feeder_fund: true }
  end

  def post_process(ctx, import_upload:, **)
    super
    # Recompute the percentages
    # Find one capital commitment per fund
    import_upload.reload
    import_upload.imported_data
                 .group_by(&:fund_id)
                 .each_value do |ccs_of_fund|
      # Pick one cc from this fund to trigger compute_percentage for the whole fund
      ccs_of_fund.first&.compute_percentage
    end
    last_cc = import_upload.reload.imported_data.last
    last_cc&.compute_percentage
    # Create remittances if required
    # Whether each fund has calls, asked once per fund instead of once per commitment (the loop creates no calls)
    fund_has_calls = Hash.new { |known, fund| known[fund] = fund.capital_calls.any? }
    # :fund and :investor are what the lines below and grant_access_to_fund read off every commitment
    import_upload.imported_data.includes(:fund, :investor).find_each do |capital_commitment|
      CapitalCommitmentRemittanceJob.perform_now(capital_commitment.id) if fund_has_calls[capital_commitment.fund]
      # Grant access rights to the fund
      capital_commitment.grant_access_to_fund
    end
    warn_about_unsubscribed_investors(import_upload)
    true
  end

  # Question 6 (docs/user_guides/capital_call_actions_and_notifications_matrix.md): the spreadsheet
  # importer is the normal onboarding path, so the proactive "nobody is subscribed to Capital Call
  # notifications" check has to run here too, not just on the single-commitment form. It runs the
  # same rule as the form (CapitalCommitmentRuleContextProvider, admin-configurable) and must run
  # AFTER grant_access_to_fund above — subscription is judged through the fund policy, which needs
  # those access rights. One aggregated alert rather than a row-level note because the results
  # sheet is already written by the time access is granted.
  # user_alerts.message is a 255-char VARCHAR, so the name list is capped and the whole message
  # truncated as a last resort.
  MAX_NAMES_IN_ALERT = 5

  def warn_about_unsubscribed_investors(import_upload)
    unsubscribed = import_upload.imported_data.includes(:investor, :fund).filter_map do |capital_commitment|
      results = ValidationRuleEvaluator.call(record: capital_commitment, entity: import_upload.entity)
      capital_commitment.investor.investor_name if results.any? { |r| r.rule.name == "capital_commitment_investor_without_notification_subscribers" }
    end.uniq.sort
    return if unsubscribed.empty?

    names = unsubscribed.first(MAX_NAMES_IN_ALERT).join(", ")
    names += " and #{unsubscribed.size - MAX_NAMES_IN_ALERT} more" if unsubscribed.size > MAX_NAMES_IN_ALERT
    message = "Imported, but no investor contacts are subscribed to Capital Call notifications for #{unsubscribed.size} investor(s): #{names}. They will not receive call notices until a contact is subscribed."
    # Shown as the standard on-screen alert when the import finishes (the same channel as the
    # "Import ... is complete" message). Persisted via create! rather than new+broadcast so the
    # warning is auditable in the user_alerts table even though there is no UI that lists past
    # alerts.
    UserAlert.create!(user_id: import_upload.user_id, entity_id: import_upload.entity_id, level: "warning", message: message.truncate(255))
  end

  def defer_counter_culture_updates
    true
  end
end
