class InvestorKycUpdate < InvestorKycAction
  step :save
  left :handle_errors, Output(:failure) => End(:failure)
  step :send_kyc_form
  step :enable_kyc
  step :validate_bank
  step :validate_pan_card
  step :updated_notification
  step :update_kyc_data
  step :journey_hook

  # Kept as a step so the pipeline is unchanged, but it no longer copies the KYC's PAN/DOB onto its
  # CKYC/KRA rows: a row records what was actually sent to the registry, and rewriting its DOB made a
  # KRA answer look like it verified a DOB it never saw. CkycKraService#fetch_kra_data brings the DOB up
  # to date (and drops the stale answer) when the next fetch is made.
  def update_kyc_data(_ctx, **)
    true
  end

  def generate_aml_report(ctx, investor_kyc:, **)
    investor_kyc.generate_aml_report(ctx[:user_id]) if investor_kyc.full_name_has_changed? && ctx[:user_id].present?
    true
  end
end
