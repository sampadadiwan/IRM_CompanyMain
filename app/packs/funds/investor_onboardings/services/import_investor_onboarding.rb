# Excel import for the "Onboard Stakeholder" wizard: one sheet row onboards one stakeholder, with
# its login, blank KYC, commitment, advisor and KYC email, exactly as the wizard does.
#
# This class is deliberately thin. It has no rules of its own:
#   * the columns, and how each cell is read, come from InvestorOnboardingColumns
#     (InvestorOnboarding.assign_from_row) - the same declaration the sample sheet is drawn from
#   * the row is checked by InvestorOnboarding's validations, the wizard's own
#   * the row is saved by InvestorOnboard, all or nothing, so a row that fails leaves nothing behind
#     while the other rows still import
#
# Create only. Updating an existing stakeholder, or adding a commitment to one, is what the
# per-record imports (Investor, InvestorKyc, CapitalCommitment ...) are for - the wizard's duplicate
# check rejects a name or email the firm already has, and so does this.
class ImportInvestorOnboarding < ImportUtil
  # The cells onboarding cannot do without; every other column is optional, as its section is
  REQUIRED_HEADERS = ["Stakeholder Name", "Primary Email", "Category"].freeze
  STANDARD_HEADERS = InvestorOnboarding.columns.map(&:header).freeze

  # No custom fields: onboarding writes a blank KYC, and the sheet has no free-form columns
  step nil, delete: :create_custom_fields

  def standard_headers
    STANDARD_HEADERS
  end

  # A sheet may leave out a whole section's columns (say, no advisor), so only the stakeholder's
  # own columns are demanded
  def optional_standard_headers
    STANDARD_HEADERS - REQUIRED_HEADERS
  end

  # A column that is not one of the standard ones is a typo, not a custom field: say so up front
  # rather than silently ignoring the cell
  def pre_process(_ctx, import_upload:, headers:, **)
    unknown = headers - STANDARD_HEADERS.map { |h| h.downcase.titleize }
    return true if unknown.empty?

    import_upload.status = "Column(s) not recognised: #{unknown.join(', ')}"
    import_upload.failed_row_count = import_upload.total_rows_count
    import_upload.save
    false
  end

  def save_row(user_data, import_upload, _custom_field_headers, _ctx)
    # The job runs as the uploader (their permissions apply, as in the wizard) in the upload's company
    onboarding = InvestorOnboarding.new(current_user: import_upload.user)
    onboarding.entity = import_upload.entity
    onboarding.assign_from_row(user_data)

    result = InvestorOnboard.call(onboarding:, import_upload:)
    return true if result.success?

    # The messages are the wizard's own, e.g. "Folio ID can't be blank"
    raise onboarding.errors.full_messages.to_sentence.presence || "The row could not be onboarded"
  end
end
