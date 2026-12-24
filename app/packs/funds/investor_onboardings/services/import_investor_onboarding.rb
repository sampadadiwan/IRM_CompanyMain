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
# Unlike the wizard, a row may name a stakeholder the firm already has, by both its name and its primary email: with a new
# Import Ref it then adds a KYC (and commitment) to it (InvestorOnboarding#reused_stakeholder). The stakeholder itself
# is never changed, and a row matching only the name or only the email is rejected, as in the wizard.
#
# The same sheet can be uploaded again: a row already imported is skipped, not repeated and not failed
# (InvestorOnboarding#skip_reason_for_row says which rows those are).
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
    # A duplicate is skipped before the rest of the row is read or checked
    skip_reason = onboarding.assign_identity_from_row(user_data).skip_reason_for_row
    return skip_row(skip_reason) if skip_reason

    onboarding.assign_from_row(user_data)
    # An outside advisor's upload is for one fund: every row goes there, whatever (or whether) the Fund cell says
    onboarding.bind_to_upload_fund(import_upload.owner)
    # An outside advisor's row that names no advisor means the advisor uploading (H4); fund staff's rows are untouched
    onboarding.default_advisor_for_row

    result = InvestorOnboard.call(onboarding:, import_upload:)
    if result.success?
      # Imported as asked, with something to know: "Success with warnings" in the results sheet
      result.notes.each { |note| warn_row(note) }
      # Saved, but something asked for did not happen (a document not generated): the row says
      # "Success with warnings" in the results sheet, and post_process sums them up for the upload
      result.warnings.each do |warning|
        warn_row(warning)
        (@documents_not_generated ||= []) << onboarding.investor_name
      end
      return true
    end

    # The messages are the wizard's own, e.g. "Folio ID can't be blank"
    raise onboarding.errors.full_messages.to_sentence.presence || "The row could not be onboarded"
  end

  MAX_NAMES_IN_ALERT = 10

  def post_process(ctx, import_upload:, **)
    messages = [skipped_rows_message(import_upload), documents_not_generated_message].compact
    report_on_upload(import_upload, messages.join(" ")) if messages.any?
    super
  end

  private

  # The per-row warnings are only in the results sheet. Like ImportCapitalRemittancePayment's
  # warn_about_skipped_verifications, the upload's status and an on-screen warning alert also say it,
  # since those are what the import summary shows.
  def report_on_upload(import_upload, message)
    import_upload.status = message
    import_upload.save
    UserAlert.create!(user_id: import_upload.user_id, entity_id: import_upload.entity_id, level: "warning", message: message.truncate(255))
  end

  # Says how many rows were really imported, because a skipped row also counts as processed (ImportUtil#skip_row)
  def skipped_rows_message(import_upload)
    return if skipped_rows_count.zero?

    "#{import_upload.processed_row_count - skipped_rows_count} imported, #{skipped_rows_count} skipped as duplicates, " \
      "#{import_upload.failed_row_count} failed. The results file says why for each row."
  end

  # The rows themselves were still imported
  def documents_not_generated_message
    names = @documents_not_generated.to_a.uniq
    return if names.empty?

    listed = names.first(MAX_NAMES_IN_ALERT).join(", ")
    listed += " and #{names.size - MAX_NAMES_IN_ALERT} more" if names.size > MAX_NAMES_IN_ALERT
    "Imported, but the commitment document was not generated for #{names.size} " \
      "#{'stakeholder'.pluralize(names.size)} (#{listed}). The results file says why for each row."
  end
end
