# The spreadsheet face of InvestorOnboarding: which sheet column feeds which form attribute, and how
# a cell is read. It is the ONE place the import's shape is declared, so the form and the import
# cannot drift apart:
#
#   * ImportInvestorOnboarding takes its STANDARD_HEADERS and its row reading from here
#   * the sample workbook and the import help screen are drawn from it (OnboardingSampleSheet)
#   * the controller's permitted params come from the model's attributes, and
#     features/investor_onboardings/import_drift.feature fails if an attribute is neither listed
#     here nor in IMPORT_EXCLUDED - so a field added to the wizard cannot be forgotten by the import
#
# Validation is deliberately NOT here. A row is checked by InvestorOnboarding's own validations
# (and saved by InvestorOnboard), exactly as the wizard does, so there is one set of rules.
module InvestorOnboardingColumns
  extend ActiveSupport::Concern

  # Raised while reading a row: a cell that names something that does not exist, or is not a
  # yes/no, a date or a number. Its message is what the results sheet shows for the row.
  class RowError < StandardError; end

  # attribute - the InvestorOnboarding attribute the cell fills
  # header   - the column heading in the sheet (matched after ImportUtil#get_headers titleizes it)
  # type     - :string, :bool (Yes/No), :date, :decimal, :phone (digits only), :tax_id, :ref, :topics
  #            (comma-separated notification topics, checked against InvestorAccess::NOTIFICATION_TOPICS), or one of the
  #            :lookup_* types, where the cell holds a NAME and the form holds an id
  # section  - :stakeholder, :user, :kyc, :commitment, :advisor or :notify: the wizard step it belongs to
  # help     - one line for the import screen and the sample sheet
  Column = Struct.new(:attribute, :header, :type, :section, :help, keyword_init: true)

  # InvestorKyc's import_ref_id column
  IMPORT_REF_ID_MAX_LENGTH = 100

  COLUMNS = [
    Column.new(attribute: :investor_name, header: "Stakeholder Name", type: :string, section: :stakeholder,
               help: "Required. If you already have a stakeholder with both this name and this primary email, the row is skipped as a duplicate; to add another KYC (and commitment) to them, add the optional Import Ref column with a new reference. If only one of the two matches, the row is not imported."),
    Column.new(attribute: :primary_email, header: "Primary Email", type: :string, section: :stakeholder,
               help: "Required. The stakeholder's own email. It gets no login: use the Email column for that. See Stakeholder Name for stakeholders you already have."),
    Column.new(attribute: :category, header: "Category", type: :string, section: :stakeholder, help: "Required. One of your stakeholder categories. Not changed on a stakeholder you already have."),
    Column.new(attribute: :tag_list, header: "Tags", type: :string, section: :stakeholder, help: "Comma separated. Not changed on a stakeholder you already have."),
    Column.new(attribute: :import_ref_id, header: "Import Ref", type: :ref, section: :stakeholder,
               help: "Optional, and not in the sample: add the column if you need it. Your own reference for the row, e.g. SHARMA-2, up to #{IMPORT_REF_ID_MAX_LENGTH} characters. A row whose reference was already imported is skipped, so a sheet can be uploaded again safely. Needed to add another KYC or commitment to a stakeholder you already have: without it, that row is skipped."),

    Column.new(attribute: :add_user, header: "Add User", type: :bool, section: :user, help: "Yes gives the person in First Name, Last Name and Email access to the stakeholder. Blank means Yes when any user column is filled."),
    Column.new(attribute: :first_name, header: "First Name", type: :string, section: :user, help: "Needed when a user is added."),
    Column.new(attribute: :last_name, header: "Last Name", type: :string, section: :user, help: "Needed when a user is added."),
    Column.new(attribute: :user_email, header: "Email", type: :string, section: :user, help: "Needed when a user is added: the email they sign in with. It can be the same as Primary Email. A user already on the stakeholder is kept as is."),
    Column.new(attribute: :call_code, header: "Country Code", type: :phone, section: :user, help: "E.g. 91. Blank uses the default."),
    Column.new(attribute: :phone, header: "Phone", type: :phone, section: :user, help: "Digits only, up to 15."),
    Column.new(attribute: :notification_topics, header: "Notification Topics", type: :topics, section: :user,
               help: "Which emails the user gets, comma separated: #{InvestorAccess::NOTIFICATION_TOPICS.keys.join(', ')}. E.g. Commitment for only the commitment agreement and commitment notices. Blank means every topic. An unknown topic fails the row."),

    Column.new(attribute: :kyc_type, header: "Kyc Type", type: :kyc_type, section: :kyc, help: "Individual (default) or Non Individual."),
    Column.new(attribute: :form_type_id, header: "Form Tag", type: :lookup_form_type, section: :kyc, help: "The tag of the KYC form to use. Blank uses your Default KYC form of that type (or the only one)."),
    # Same header as the KYC import (ImportInvestorKyc), so one client sheet's column works for both
    Column.new(attribute: :pan, header: "Pan/Tax Id", type: :tax_id, section: :kyc, help: "Optional. The investor's PAN, EIN, SSN/TIN or other tax id, up to 15 characters. Saved on the KYC; the investor sees it filled in. A tax id already on another stakeholder's KYC is not refused."),
    Column.new(attribute: :esign_emails, header: "Investor Signatory Emails", type: :string, section: :kyc, help: "Who signs for the investor. Comma separated. Saved on the KYC and copied to the commitment, so its documents go to them for eSign."),

    Column.new(attribute: :add_commitment, header: "Add Commitment", type: :bool, section: :commitment, help: "Yes adds a commitment. Blank means Yes when any commitment column is filled."),
    Column.new(attribute: :fund_id, header: "Fund", type: :lookup_fund, section: :commitment, help: "Fund name, as in your funds list."),
    Column.new(attribute: :commitment_date, header: "Commitment Date", type: :date, section: :commitment, help: "In your locale's date format (dd/mm/yyyy, or mm/dd/yyyy for US), or yyyy-mm-dd. Blank means today."),
    Column.new(attribute: :orig_folio_committed_amount, header: "Committed Amount", type: :decimal, section: :commitment, help: "In the fund's currency. Usually 0 at onboarding."),
    Column.new(attribute: :unit_type, header: "Unit Type", type: :string, section: :commitment, help: "Optional."),
    Column.new(attribute: :fund_close, header: "Fund Close", type: :string, section: :commitment, help: "Needed when a commitment is added."),
    Column.new(attribute: :folio_id, header: "Folio Id", type: :string, section: :commitment, help: "Blank takes the fund's next folio id when the fund numbers folios itself."),
    Column.new(attribute: :commitment_template, header: "Commitment Template", type: :string, section: :commitment, help: "Name of the fund's commitment template to generate for this investor. Several, separated by commas (PPM, Consent), generate one document each. Blank generates all of them."),
    Column.new(attribute: :generate_documents, header: "Generate Document", type: :bool, section: :commitment, help: "Yes generates the Commitment Template's document for the new commitment as soon as the row is imported. Needs a Commitment Template. Skipped, with a warning, when the template generates only for verified KYCs. Blank means No."),

    Column.new(attribute: :add_advisor, header: "Add Advisor", type: :bool, section: :advisor, help: "Yes adds an investor advisor. Needs a commitment. Blank means Yes when any advisor column is filled."),
    Column.new(attribute: :advisor_email, header: "Advisor Email", type: :advisor_emails, section: :advisor,
               help: "Needed when an advisor is added. For several advisors, separate the emails with commas: each must already have an investor advisor login, and the advisor name and firm columns are then ignored. If any one cannot be added, the row is not imported."),
    Column.new(attribute: :advisor_first_name, header: "Advisor First Name", type: :string, section: :advisor, help: "Needed when an advisor is added."),
    Column.new(attribute: :advisor_last_name, header: "Advisor Last Name", type: :string, section: :advisor, help: "Needed when an advisor is added."),
    Column.new(attribute: :advisor_entity_id, header: "Advisor Firm", type: :lookup_advisor_firm, section: :advisor, help: "The advisor's firm. An advisor firm already on CapHive with this name is used, otherwise a new firm is created."),
    Column.new(attribute: :advisor_notification_topics, header: "Advisor Notification Topics", type: :topics, section: :advisor,
               help: "Which of this stakeholder's emails the advisor gets, comma separated, as for Notification Topics. Blank means every topic."),

    Column.new(attribute: :send_notification, header: "Send Kyc Email", type: :bool, section: :notify, help: "Yes queues the KYC email. Needs a user or an advisor on the row. Blank means No."),
    Column.new(attribute: :kyc_required_notification_id, header: "Kyc Email Template", type: :lookup_kyc_notification, section: :notify, help: "Subject of one of your KYC required emails. Blank uses the latest.")
  ].freeze

  # Wizard attributes a sheet cannot fill, each with the reason. The drift guard requires every
  # attribute to be in COLUMNS or here.
  IMPORT_EXCLUDED = {
    investment_opportunity_id: "an interest is entered one prospect at a time, by an advisor on Onboard LPs",
    deal_id: "as investment_opportunity_id",
    secondary_sale_id: "as investment_opportunity_id",
    interest_amount: "goes with investment_opportunity_id or deal_id",
    interest_quantity: "goes with secondary_sale_id",
    interest_price: "goes with secondary_sale_id",
    advisor_entity_name: "set from the Advisor Firm column when the name is not a firm the company already works with",
    notification_kind: "imports only send the KYC required email; the ad-hoc kind is a fund-specific wizard choice",
    custom_notification_id: "ad-hoc notifications are not importable (see notification_kind)"
  }.freeze

  # Sections that are switched on by a toggle column (Add User, ...) and the toggle's attribute
  TOGGLES = { user: :add_user, commitment: :add_commitment, advisor: :add_advisor }.freeze

  class_methods do
    def columns
      COLUMNS
    end

    # Every attribute the wizard form posts. The controller permits exactly these, so adding an
    # attribute makes it submittable with no second list to edit.
    def form_attributes
      attribute_names.map(&:to_sym)
    end

    def column_for_header(header)
      COLUMNS.find { |c| c.header.downcase.titleize == header }
    end
  end

  # What says whether a row is a duplicate (InvestorOnboarding#skip_reason_for_row). Plain text cells, so reading them
  # cannot fail
  IDENTITY_ATTRIBUTES = %i[import_ref_id investor_name primary_email].freeze

  # Read only those cells of the row; #assign_from_row then reads them all
  def assign_identity_from_row(row)
    @from_row = true
    COLUMNS.each do |column|
      next unless IDENTITY_ATTRIBUTES.include?(column.attribute)

      value = row[column.header.downcase.titleize].to_s.strip
      public_send(:"#{column.attribute}=", read_cell(column, value)) if value.present?
    end
    self
  end

  # Fill this onboarding from one sheet row, a Hash of titleized header => cell (blank cells are
  # blank strings or nil). Columns missing from the row are left at their defaults.
  # Raises RowError for a cell that cannot be read; every other problem is left to #valid?.
  def assign_from_row(row)
    # Turns on the import's own rules: the user's email is its own column, and a stakeholder can be reused
    @from_row = true
    COLUMNS.each do |column|
      value = row[column.header.downcase.titleize].to_s.strip
      next if value.blank?

      public_send(:"#{column.attribute}=", read_cell(column, value))
    rescue RowError => e
      raise RowError, "#{column.header}: #{e.message}"
    end
    infer_section_toggles(row)
    # Whether the row itself said anything about the advisor, for the default advisor (#default_advisor_for_row)
    @advisor_toggle_in_row = row[COLUMNS.find { |c| c.attribute == :add_advisor }.header.downcase.titleize].to_s.strip.present?
    # The wizard pre-fills today (the controller); a sheet that leaves the cell blank gets the same
    self.commitment_date ||= Time.zone.today if add_commitment
    self
  end

  private

  # A section whose toggle cell is blank is on when any of its other columns has a value, so a row
  # that fills in the fund does not also need "Add Commitment = Yes".
  def infer_section_toggles(row)
    TOGGLES.each do |section, toggle|
      toggle_column = COLUMNS.find { |c| c.attribute == toggle }
      next if row[toggle_column.header.downcase.titleize].to_s.strip.present?

      filled = COLUMNS.any? { |c| c.section == section && c != toggle_column && fills_section?(c, row[c.header.downcase.titleize]) }
      public_send(:"#{toggle}=", true) if filled
    end
  end

  # Whether a cell switches its section on. A Yes/No cell saying No asks for nothing, so "Generate
  # Document = No" on a row with no commitment must not turn the commitment on (and then fail it for
  # want of a fund); any other filled cell does.
  def fills_section?(column, cell)
    value = cell.to_s.strip
    return false if value.blank?

    !(column.type == :bool && %w[no n false 0].include?(value.downcase))
  end

  def read_cell(column, value)
    case column.type
    when :string then value
    when :bool then read_bool(value)
    when :date then read_date(value)
    when :decimal then read_decimal(value)
    when :phone then read_phone(value)
    when :tax_id then read_tax_id(value)
    # A ref typed as a number can come back as 1001.0; a text one such as V1.0 is kept as it is
    when :ref then value.sub(/\A(\d+)\.0\z/, '\1')
    when :topics then read_topics(value)
    when :kyc_type then read_kyc_type(value)
    when :lookup_fund then read_fund(value)
    when :lookup_form_type then read_form_type(value)
    when :lookup_advisor_firm then read_advisor_firm(value)
    when :advisor_emails then read_advisor_emails(value)
    when :lookup_kyc_notification then read_kyc_notification(value)
    else raise ArgumentError, "unknown column type #{column.type}"
    end
  end

  def read_bool(value)
    return true if %w[yes y true 1].include?(value.downcase)
    return false if %w[no n false 0].include?(value.downcase)

    raise RowError, "'#{value}' is not Yes or No"
  end

  # Read in the app's locale, as every screen and the other imports do (Date.local_parse, which uses
  # date.formats.default): dd/mm/yyyy for en, mm/dd/yyyy for en-US. yyyy-mm-dd is read in any locale.
  # The locale is the uploader's (ActiveJob runs the import in the locale of the request that queued it)
  def read_date(value)
    Date.local_parse(value)
  rescue StandardError
    raise RowError, "'#{value}' is not a date. Use #{Time.zone.today.strftime(I18n.t('date.formats.default'))} (day, month and year in that order) or yyyy-mm-dd"
  end

  # "commitment, kyc" -> "Commitment, KYC". An unknown topic fails the row: a user with topics set gets only
  # those, so a typo would quietly cut them off from every email.
  def read_topics(value)
    InvestorAccess.parse_notification_topics(value)
  rescue InvestorAccess::UnknownNotificationTopic => e
    raise RowError, e.message
  end

  def read_decimal(value)
    BigDecimal(value.delete(","))
  rescue ArgumentError
    raise RowError, "'#{value}' is not a number"
  end

  # Spreadsheets turn 9876543210 into 9876543210.0 and "+91" into text: keep only the digits
  def read_phone(value)
    value.delete_suffix('.0').gsub(/\D/, "")
  end

  # A tax id is text, but a cell typed as a number (a US SSN or EIN without dashes) comes back as
  # 123456789.0: drop that suffix and keep every other character as written (InvestorOnboarding#pan=
  # trims and upper-cases it)
  def read_tax_id(value)
    value.delete_suffix(".0")
  end

  def read_kyc_type(value)
    kyc_type = value.split.map(&:capitalize).join(" ")
    return kyc_type if InvestorKyc.kyc_types.value?(kyc_type)

    raise RowError, "'#{value}' is not valid. Use Individual or Non Individual"
  end

  def read_fund(value)
    fund = entity&.funds&.find_by(name: value)
    # An outside advisor learns nothing about the company's other funds: an unknown name gets the same answer as another
    # fund's name (the sheet's own fund check, bind_to_upload_fund)
    return(fund&.id || 0) if delegated?

    raise RowError, "fund '#{value}' not found" unless fund

    fund.id
  end

  # The wizard lists a blank-tag form as "Default"; a sheet may say that or leave the cell blank.
  # Read after Kyc Type (COLUMNS order), since the form must be of the row's KYC class.
  def read_form_type(value)
    form_types = entity&.form_types&.where(name: kyc_class_name)
    form_type = form_types&.detect { |ft| (ft.tag.presence || "Default").casecmp?(value) }
    raise RowError, "no #{kyc_type} KYC form is tagged '#{value}'" unless form_type

    form_type.id
  end

  # One email is the wizard's own advisor step, passed on as typed. Several ("a@x.com, b@x.com") name advisors who all have
  # logins already (InvestorOnboarding#several_advisors?); the same email twice counts once.
  def read_advisor_emails(value)
    emails = value.split(",").map(&:strip).compact_blank.uniq(&:downcase)
    return emails.first || value if emails.size < 2

    self.several_advisor_emails = emails.map(&:downcase)
    emails.join(", ")
  end

  # A firm the company already works with is chosen by id; any other name is passed as typed, as "Other"
  # is in the wizard (the name is then matched or created by AddFolioInvestorAdvisor)
  def read_advisor_firm(value)
    firm = advisor_firms.detect { |f| f.name.casecmp?(value) }
    return firm.id.to_s if firm

    self.advisor_entity_name = value
    InvestorOnboarding::NEW_FIRM
  end

  def read_kyc_notification(value)
    notification = kyc_required_notifications.find_by(subject: value)
    raise RowError, "no KYC required email with subject '#{value}'" unless notification

    notification.id
  end
end
