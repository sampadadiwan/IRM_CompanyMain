# The one-screen "Onboard Stakeholder" wizard: everything a fund team does to get a new LP a KYC
# to fill in — stakeholder, its login, a blank KYC, a commitment, the advisor on that commitment
# and the KYC email — collected in one form and saved together by InvestorOnboard.
#
# Not a table: the records it produces are ordinary Investor / InvestorAccess / InvestorKyc /
# CapitalCommitment / InvestorAdvisor rows, each saved through its own existing operation.
class InvestorOnboarding
  include ActiveModel::Model
  include ActiveModel::Attributes
  # Sheet columns <-> attributes, for the Excel import (see the module's header)
  include InvestorOnboardingColumns

  NOTIFICATION_KINDS = %w[kyc_required adhoc].freeze
  ADHOC_KYC_EMAIL_METHOD = "adhoc_kyc_notification".freeze
  KYC_REQUIRED_EMAIL_METHOD = "notify_kyc_required".freeze

  attr_accessor :current_user
  # The company being onboarded into. The wizard leaves it unset (it is the user's own company); an
  # import sets it to the upload's entity, which is what the upload was authorised against
  attr_writer :entity

  # 1. Stakeholder
  attribute :investor_name, :string
  attribute :primary_email, :string
  attribute :category, :string
  attribute :tag_list, :string

  # 2. Login for the primary email
  attribute :add_user, :boolean, default: false
  attribute :first_name, :string
  attribute :last_name, :string
  attribute :call_code, :string
  attribute :phone, :string
  # The user's Notification Topics (InvestorAccess#tag_list), e.g. "Commitment" so they are sent only the
  # commitment emails. Blank = every topic. Canonical topic names: the import checks them
  # (InvestorAccess.parse_notification_topics) before they get here.
  attribute :notification_topics, :string

  # 3. KYC
  attribute :kyc_type, :string, default: "Individual"
  attribute :form_type_id, :integer
  # Who signs for the investor (comma separated). Saved on the KYC and copied to the commitment,
  # whose esign_emails are the signatories of the documents generated for it
  attribute :esign_emails, :string
  # The investor's tax id (PAN in India, EIN or SSN/TIN in the US, ...), saved on the new KYC's PAN column -
  # the one Tax ID field the KYC form, the KYC import and the CRM matcher already use. Optional: the LP
  # still fills in the rest of the KYC. Named pan, not tax_id, so the parameter filter (/\Apan\z/i in
  # filter_parameter_logging.rb) keeps it out of the logs.
  attribute :pan, :string
  # InvestorKyc's PAN column is 15 characters
  PAN_MAX_LENGTH = 15

  # 4. Commitment
  attribute :add_commitment, :boolean, default: false
  attribute :fund_id, :integer
  attribute :commitment_date, :date
  attribute :orig_folio_committed_amount, :decimal, default: 0
  attribute :unit_type, :string
  attribute :fund_close, :string
  attribute :folio_id, :string
  # The name of one of the fund's Commitment Templates. Saved on the commitment
  # (CapitalCommitment#commitment_template_name), so generating commitment documents makes only
  # this one for it, not every template the fund has
  attribute :commitment_template, :string
  # Generate that template's document for the new commitment as soon as the onboarding is saved
  # (InvestorOnboard#generate_commitment_document), instead of waiting for someone to click Generate.
  # Commitment documents only. Needs commitment_template; ignored without a commitment, like the other
  # commitment fields. The template's own "Generate only when KYC is verified" still applies, and the
  # new KYC is never verified yet - so for such a template nothing is generated and a warning says why.
  attribute :generate_documents, :boolean, default: false

  # 4b. In place of the commitment: an outside advisor's prospect sends an interest in the opportunity, deal or secondary
  # sale the advisor holds Onboard on (OnboardingTarget; docs/rm_removal_plan.md, piece B). The firm decides on it.
  attribute :investment_opportunity_id, :integer
  attribute :deal_id, :integer
  attribute :secondary_sale_id, :integer
  # What they would put in, for an opportunity or a deal
  attribute :interest_amount, :decimal
  # The shares they would buy and at what price, for a sale. A fixed-price sale sets the price itself
  attribute :interest_quantity, :integer
  attribute :interest_price, :decimal
  # The interests table's quantity is a 4-byte number
  MAX_INTEREST_QUANTITY = 2_147_483_647

  # 5. Investor advisor
  attribute :add_advisor, :boolean, default: false
  attribute :advisor_email, :string
  attribute :advisor_first_name, :string
  attribute :advisor_last_name, :string
  # The advisor's firm: one the company already works with (advisor_firms, by id), or NEW_FIRM with a
  # name typed in advisor_entity_name, which joins the advisory firm of that name or creates a new one
  attribute :advisor_entity_id, :string
  attribute :advisor_entity_name, :string
  # Import only: the user's own email (the Email column). The wizard's user is always the primary email (#access_email).
  # Not an `attribute`, so the wizard's form cannot post it.
  attr_reader :user_email

  # Import only: the uploader's own reference for the row (the Import Ref column), saved on the KYC. A row whose ref is
  # already on a KYC is skipped (#skip_reason_for_row). Not an `attribute`, so the wizard's form cannot post it.
  attr_reader :import_ref_id

  # Import only: the emails of a row that names more than one advisor (InvestorOnboardingColumns#read_advisor_emails).
  # Not an `attribute`, so the wizard's form cannot post it.
  attr_accessor :several_advisor_emails

  # The advisor's Notification Topics, saved on the access the advisor is given to this stakeholder
  attribute :advisor_notification_topics, :string
  NEW_FIRM = "other".freeze

  # 6. Notification
  attribute :send_notification, :boolean, default: false
  attribute :notification_kind, :string, default: "kyc_required"
  # The ad-hoc email (one of the fund's adhoc_notifications)
  attribute :custom_notification_id, :integer
  # The KYC required email (one of the company's kyc_required_notifications). Blank does
  # what InvestorKyc#send_kyc_form does without one: the latest of them, or CapHive's standard email if none
  attribute :kyc_required_notification_id, :integer

  # Stripped, and blank becomes nil, so "  " is caught by the presence checks
  %i[investor_name primary_email first_name last_name advisor_email advisor_first_name advisor_last_name advisor_entity_name folio_id fund_close commitment_template].each do |attr|
    define_method(:"#{attr}=") { |value| super(value.to_s.strip.presence) }
  end

  def user_email=(value)
    @user_email = value.to_s.strip.presence
  end

  def import_ref_id=(value)
    @import_ref_id = value.to_s.strip.presence
  end

  validates :investor_name, :primary_email, :category, presence: true
  validates :primary_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :tag_list, length: { maximum: 120 }
  # Checked here, not left to InvestorKyc: a fund user's KYC save skips the KYC's own validations, so a
  # longer value would only fail at the database. No format check - PAN, EIN, SSN and GIFT/Mauritius ids all differ.
  validates :pan, length: { maximum: PAN_MAX_LENGTH }
  validates :import_ref_id, length: { maximum: IMPORT_REF_ID_MAX_LENGTH }
  validates :kyc_type, inclusion: { in: InvestorKyc.kyc_types.values }
  validate :esign_emails_are_valid
  validate :notification_topics_are_known

  with_options if: :add_user do
    validates :first_name, :last_name, presence: true
    validates :phone, length: { maximum: 15 }
    validate :row_names_the_users_email
  end

  with_options if: :add_commitment do
    validates :fund_id, :commitment_date, :fund_close, presence: true
    validates :orig_folio_committed_amount, numericality: { greater_than_or_equal_to: 0 }
    validates :folio_id, presence: true, unless: -> { fund&.auto_folio_id? }
    # Nothing to generate without a template: say so rather than silently generating nothing
    validates :commitment_template, presence: { message: "is needed to generate the document: pick the template, or don't ask for the document to be generated" }, if: :generate_documents
  end

  with_options if: :for_interest? do
    validates :interest_amount, numericality: { greater_than: 0 }, unless: :for_sale?
    validate :interest_is_allowed
  end

  with_options if: :for_sale? do
    validates :interest_quantity, numericality: { greater_than: 0, less_than_or_equal_to: MAX_INTEREST_QUANTITY }
    validates :interest_price, numericality: { greater_than: 0 }, unless: -> { delegated_target&.price_type == "Fixed Price" }
  end

  # Several advisors must all exist already, so no name or firm is asked for: nothing is created from them
  validate :several_advisors_are_advisors, if: :several_advisors?
  with_options if: :single_advisor? do
    # Names are asked for every time, not only for a new advisor: whether an email already has a
    # login is not something this form reveals (see InvestorOnboardingsController#advisor_lookup)
    validates :advisor_email, :advisor_first_name, :advisor_last_name, :advisor_entity_id, presence: true
    validates :advisor_entity_name, presence: true, if: :new_advisor_firm?
    validates :advisor_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
    validate :advisor_firm_is_known
    validate :delegated_advisor_is_a_colleague
  end

  validates :notification_kind, inclusion: { in: NOTIFICATION_KINDS }, if: :send_notification
  validate :form_type_matches_kyc_type
  validate :fund_is_ours
  validate :commitment_template_is_the_funds
  validate :advisor_needs_commitment
  validate :notification_has_recipients
  validate :adhoc_notification_is_valid
  validate :kyc_required_notification_is_valid
  validate :stakeholder_is_new
  validate :delegated_authority_is_held
  validate :company_can_be_onboarded_by_an_advisor

  # Error messages use the wizard's own labels ("Folio ID can't be blank", not "Folio ...")
  ATTRIBUTE_LABELS = {
    investor_name: "Stakeholder name", user_email: "Email", import_ref_id: "Import Ref", advisor_entity_id: "Advisor firm", form_type_id: "KYC form", fund_id: "Fund", folio_id: "Folio ID",
    orig_folio_committed_amount: "Amount", esign_emails: "Investor signatory emails", commitment_template: "Commitment template", advisor_entity_name: "Advisor firm", custom_notification_id: "Notification",
    kyc_required_notification_id: "KYC required notification", generate_documents: "Generate document",
    add_advisor: "Investor advisor", send_notification: "KYC email", notification_kind: "Notification",
    investment_opportunity_id: "Opportunity", deal_id: "Deal", secondary_sale_id: "Secondary sale",
    interest_amount: "Amount of interest", interest_quantity: "Number of shares", interest_price: "Price per share",
    notification_topics: "Notification Topics", advisor_notification_topics: "Advisor Notification Topics"
  }.freeze

  def self.human_attribute_name(attr, options = {})
    # The Tax ID's label is the KYC form's own, per the app's locale ("PAN / Tax ID", or "Tax ID" for en-US)
    return tax_id_label if attr.to_sym == :pan

    ATTRIBUTE_LABELS[attr.to_sym] || super
  end

  # Same lookup as LocaleHelper#sys_t('investor_kyc.tax_id'), which views use for this label
  def self.tax_id_label
    # us-spv-investor-onboarding — on the US site it is saved on the KYC's tax_id
    return InvestorKyc.human_attribute_name(:tax_id) if InvestorKyc.us_tax_id?

    I18n.t("investor_kyc.tax_id", locale: ENV.fetch("APP_LOCALE", "en").to_sym, default: "Tax ID")
  end

  # Spaces trimmed and upper case, as InvestorKyc normalizes its PAN; blank becomes nil
  def pan=(value)
    super(value.to_s.strip.upcase.presence)
  end

  # The company the records are made in. Fund staff: their own company (the wizard) or the upload's (an
  # import). An outside advisor: the company of the fund (or opportunity, deal, sale) they hold Onboard on - taken from it, never
  # from a request value, and never their own firm. Worked example H1 / X2 — openspec/changes/advisor-lp-onboarding/design.md#d4--the-fund-company-comes-from-the-fund
  def entity
    @entity || delegated_fund&.entity || delegated_target&.entity || current_user&.entity
  end

  # The fund an outside advisor is onboarding into: one of the funds they hold Onboard on (OnboardingAuthority), or nil.
  # Looked up only from fund_id and only among their own Onboard funds, so a tampered id finds nothing.
  def delegated_fund
    return nil if current_user.nil? || fund_id.blank?
    return @delegated_fund if defined?(@delegated_fund) && @delegated_fund_id == fund_id

    @delegated_fund_id = fund_id
    @delegated_fund = OnboardingAuthority.funds_for(current_user).find_by(id: fund_id)
  end

  # The opportunity, deal or sale named by the request, as OnboardingTarget kinds. More than one is refused
  # (interest_is_allowed)
  def prospect_kinds
    OnboardingTarget::PROSPECT_KINDS.select { |kind| public_send(kind.id_attribute).present? }
  end

  def prospect_kind
    prospect_kinds.first
  end

  # The same as delegated_fund for an opportunity, deal or sale: one the advisor holds Onboard on, or nil
  def delegated_target
    kind = prospect_kind
    return nil if current_user.nil? || kind.nil?

    # Looked up once for each id asked about
    @delegated_targets ||= {}
    @delegated_targets.fetch([kind.key, public_send(kind.id_attribute)]) do |key|
      @delegated_targets[key] = OnboardingAuthority.records_for(current_user, kind).find_by(id: key.last)
    end
  end

  # The prospect comes in with an interest in an opportunity, deal or sale, not a commitment in a fund
  def for_interest?
    prospect_kind.present?
  end

  def for_sale?
    prospect_kind&.key == :secondary_sale
  end

  # Is a KYC part of this onboarding? Always for a fund (and for a stakeholder alone). For a prospect it is the firm's
  # "Ask for KYC" setting on the opportunity, deal or sale: the person onboarding can neither skip it nor add it.
  # openspec/changes/stakeholder-onboarding-io-deals-secondaries/design.md, "Ask for KYC"
  def asks_for_kyc?
    !for_interest? || delegated_target&.asks_for_kyc? == true
  end

  # The KYC form the fund, opportunity, deal or sale takes for this KYC type (KycFormSettings), or nil: then the person
  # onboarding picks, as always
  def required_kyc_form
    parent = for_interest? ? delegated_target : (fund if add_commitment)
    parent&.kyc_form_type_for(kyc_class_name)
  end

  # The only email of the wizard is about the KYC, so without one there is nothing to send, whatever was posted
  def send_notification
    super && asks_for_kyc?
  end

  # What the advisor is given access to for this stakeholder: the commitment's fund, or what the interest is in
  def advisor_target
    for_interest? ? delegated_target : fund
  end

  # True when the user is onboarding into a company they are not staff of (an outside advisor acting on the
  # strength of an Onboard permission, see OnboardingAuthority). Staff keep every rule as it was.
  def delegated?
    current_user.present? && entity.present? && !OnboardingAuthority.staff_of?(current_user, entity)
  end

  # The advisor step as an advisor first sees it: themselves, in their own firm. They may change it to a colleague
  # or switch it off (the screen warns first). D7 — openspec/changes/advisor-lp-onboarding/design.md#d7--default-advisor
  def default_advisor_to_current_user
    return self if current_user.nil?

    firm = current_user.advisor_entity || current_user.entity
    self.add_advisor = true
    self.advisor_email = current_user.email
    self.advisor_first_name = current_user.first_name
    self.advisor_last_name = current_user.last_name
    self.advisor_entity_id = firm&.id.to_s
    self
  end

  # An outside advisor's sheet is uploaded FOR one fund (the upload's owner), so every row goes into that fund: the sheet
  # needs no Fund column, and a row that names another fund is refused rather than quietly onboarded into the wrong one.
  # Staff uploads are untouched. Examples H3, E5, E13 — openspec/changes/advisor-lp-onboarding/design.md#d10--an-advisors-sheet-is-bound-to-its-fund
  def bind_to_upload_fund(upload_fund)
    return self unless delegated? && upload_fund.is_a?(Fund)

    if fund_id.present? && fund_id != upload_fund.id
      raise InvestorOnboardingColumns::RowError, "Fund: this upload is for #{upload_fund.name}. Leave the Fund column blank, or use #{upload_fund.name}"
    end

    self.fund_id = upload_fund.id
    self.add_commitment = true
    self.commitment_date ||= Time.zone.today
    self
  end

  # A sheet row that says nothing about an advisor (no Add Advisor cell, no advisor cells) means the uploader
  # when the uploader is an outside advisor; an explicit "Add Advisor = No" is respected. Example H4 / E9.
  def default_advisor_for_row
    default_advisor_to_current_user if delegated? && !advisor_decided_by_row?
    self
  end

  def advisor_decided_by_row?
    add_advisor || @advisor_toggle_in_row
  end

  def fund
    return @fund if defined?(@fund) && @fund&.id == fund_id

    @fund = fund_id.present? && entity ? entity.funds.find_by(id: fund_id) : nil
  end

  # Spaces dropped, as InvestorKyc and CapitalCommitment normalize them
  def esign_emails=(value)
    super(value.to_s.gsub(/\s+/, "").presence)
  end

  # The fund's Commitment Template named commitment_template (case as the sheet gives it does not
  # matter), or nil. Its own name is what the commitment stores.
  def commitment_template_document
    commitment_template_documents.first
  end

  # The names in commitment_template: one, or several separated by commas ("PPM, Consent") so one
  # investor gets several agreements (e.g. a PPM and a consent) from the one row.
  def commitment_template_names
    commitment_template.to_s.split(",").map(&:strip).compact_blank.uniq(&:downcase)
  end

  # The fund's template for each name that matches one, in the order given
  def commitment_template_documents
    return [] if fund.nil?

    templates = fund.documents.templates.where(owner_tag: "Commitment Template").to_a
    commitment_template_names.filter_map { |name| templates.detect { |t| t.name.casecmp?(name) } }
  end

  def kyc_class_name
    kyc_type == "Non Individual" ? "NonIndividualKyc" : "IndividualKyc"
  end

  # [[label, id], ...] per KYC class, for the KYC step's form-type select. More than one row with
  # the same name is how an entity keeps several KYC forms (e.g. GIFT, Mauritius), told apart by tag.
  def kyc_form_type_options
    return {} unless entity

    # What an outside advisor onboards into is known from the start, so a form it is set to is the only choice (and the
    # select hides). Fund staff pick the fund a step later: InvestorOnboard#create_kyc uses its form then.
    parent = delegated_target || delegated_fund
    entity.form_types.where(name: %w[IndividualKyc NonIndividualKyc]).order(:id).group_by(&:name).to_h do |name, form_types|
      form_types = [parent.kyc_form_type_for(name)] if parent&.kyc_form_type_for(name)
      [name, form_types.map { |ft| [ft.tag.presence || "Default", ft.id] }]
    end
  end

  def investor_categories
    Investor.INVESTOR_CATEGORIES(entity)
  end

  def adhoc_notifications
    return CustomNotification.none unless fund

    fund.custom_notifications.enabled.where(email_method: ADHOC_KYC_EMAIL_METHOD)
  end

  # The company's own "KYC required" emails, for the Notify step's dropdown. Looked up the way
  # InvestorKycMailer looks them up (enabled, for_type InvestorKyc), so the one picked is the one sent.
  # With none, CapHive's standard "Kindly update your KYC details" email goes out.
  def kyc_required_notifications
    return CustomNotification.none unless entity

    entity.custom_notifications.enabled.for_type("InvestorKyc").where(email_method: KYC_REQUIRED_EMAIL_METHOD)
  end

  # The firm's stakeholder already holding this name or primary email (attr :investor_name / :primary_email),
  # or nil. Investor validates both unique per firm, so a duplicate would fail the whole onboarding at
  # Onboard - this lets the form, and the wizard's live check on the Stakeholder step
  # (InvestorOnboardingsController#stakeholder_check), say so up front. Compared the way Investor's
  # uniqueness validation compares: name normalized as Investor normalizes it, and the column collation
  # (case-insensitive on MySQL) for both.
  def self.existing_stakeholder(entity, attr, value)
    value = attr.to_sym == :investor_name ? value.to_s.strip.squeeze(" ") : value.to_s.strip
    return nil if entity.nil? || value.blank?

    Investor.where(entity_id: entity.id, attr => value).first
  end

  # The email the stakeholder's own user signs in with
  def access_email
    @from_row ? user_email : primary_email
  end

  # The stakeholder a sheet row adds another KYC (and commitment) to: the one with BOTH this name and this primary
  # email, else nil. Never for the wizard, nor for an outside advisor: they could otherwise make themselves the
  # advisor of any of the company's stakeholders.
  def reused_stakeholder
    return nil if !@from_row || delegated?

    by_name = existing_stakeholder(:investor_name)
    by_name if by_name && by_name == existing_stakeholder(:primary_email)
  end

  # Why a sheet row is a duplicate to skip, or nil to import it. Asked once its ref, name and primary email are read and
  # before any other cell is (InvestorOnboardingColumns#assign_identity_from_row), so a repeated row is skipped even when
  # something else on it is no longer valid, e.g. a fund renamed since.
  #
  #   ref given, already on a KYC of the company -> skip
  #   ref given, not used yet                    -> import; an existing stakeholder gets another KYC (#reused_stakeholder)
  #   no ref, the stakeholder exists             -> skip: nothing says this is another KYC rather than the same row again
  #   no ref, a new stakeholder                  -> import
  #
  # A row matching only the name or only the email is not a duplicate: #stakeholder_is_new refuses it. Nor is an outside
  # advisor's row for an existing stakeholder: it is refused as before, as they may not add to one.
  def skip_reason_for_row
    return ref_already_imported if import_ref_id

    existing = reused_stakeholder
    "#{existing.investor_name} already exists. To add another KYC or commitment to it, enter a new Import Ref on the row" if existing
  end

  def existing_stakeholder(attr)
    self.class.existing_stakeholder(entity, attr, public_send(attr))
  end

  # A KYC in the firm already holding this Tax ID (attr :pan), or nil. Unlike the name and email this
  # is not refused - one person can hold through two stakeholders - but it usually means the investor
  # is already here under another name, so the KYC step warns about it as it is typed
  # (InvestorOnboardingsController#tax_id_check). Compared as InvestorKyc stores it (trimmed, upper case).
  def self.existing_tax_id_kyc(entity, value)
    value = value.to_s.strip.upcase
    return nil if entity.nil? || value.blank?

    # E24 — a US tax ID is found with or without its dashes (UsTaxIdentity)
    InvestorKyc.where(entity_id: entity.id, InvestorKyc.tax_identifier_column => InvestorKyc.tax_identifier_forms(value)).order(:id).first
  end

  DUPLICATE_MESSAGES = {
    investor_name: "is already the name of a stakeholder in your firm",
    primary_email: "is already the primary email of a stakeholder in your firm"
  }.freeze

  # The advisory firms the company already works with - the firm dropdown on the advisor step.
  # An outside advisor's own firm is always among them: they are the default advisor, and the company
  # may never have worked with their firm before.
  def advisor_firms
    return Entity.none unless entity

    # An outside advisor is not shown the company's other advisory relationships: only their own firm (or a new one)
    return Entity.where(id: (current_user.advisor_entity || current_user.entity).id) if delegated?

    InvestorAdvisor.advisor_firms_for(entity).order(:name)
  end

  # An outside advisor can only hand the LP to someone already on their own firm's employee list: no new login, no new
  # firm is made for them (decided with the user, 2026-12-21). Example E8, E14.
  def delegated_advisor_is_a_colleague
    return unless delegated? && advisor_email.present?

    return if colleague?(User.find_by(email: advisor_email.to_s.strip.downcase))

    errors.add(:advisor_email, "is not a colleague in your firm. Pick someone from your own firm who already has a login")
  end

  # Someone on the outside advisor's own firm's employee list
  def colleague?(advisor)
    firm = current_user.advisor_entity || current_user.entity
    advisor.present? && firm.present? && advisor.entity_id == firm.id
  end

  def several_advisors?
    add_advisor && several_advisor_emails.present?
  end

  def single_advisor?
    add_advisor && !several_advisors?
  end

  # Every email that cannot be an advisor is named, so one import shows all there is to fix. Whatever else could
  # stop one (InvestorAdvisor's own rules) is reported when InvestorOnboard adds them, and undoes the row.
  def several_advisors_are_advisors
    users = User.where(email: several_advisor_emails).includes(:roles).index_by { |user| user.email.downcase }
    several_advisor_emails.each do |email|
      problem = several_advisor_problem(users[email])
      errors.add(:base, "Investor advisor #{email} #{problem}") if problem
    end
  end

  # Why this user cannot be one of several advisors, or nil
  def several_advisor_problem(advisor)
    # An outside advisor is told only this, not whether a stranger's email has a login
    return colleague?(advisor) ? nil : "is not a colleague in your firm who already has a login" if delegated?
    return "does not have a login. Several advisors can be added only when all of them already have one" if advisor.nil?

    "is not set up as an investor advisor" unless advisor.has_cached_role?(:investor_advisor)
  end

  def new_advisor_firm?
    advisor_entity_id == NEW_FIRM
  end

  # The picked firm (nil for a new one), only ever one of advisor_firms
  def advisor_firm
    advisor_firms.find_by(id: advisor_entity_id) unless new_advisor_firm? || advisor_entity_id.blank?
  end

  def notify_kyc_required?
    send_notification && notification_kind == "kyc_required"
  end

  def notify_adhoc?
    send_notification && notification_kind == "adhoc"
  end

  # The company a stakeholder with this primary email would be linked to (Investor#find_or_build_investor_entity, so
  # always the same answer as the save): may an outside advisor bring it in? Only a new company, or one that is an
  # investor. The advisor becomes an advisor OF that company, so with a fund company's or a portfolio company's email
  # they would be let into its stakeholders and KYCs.
  def self.advisor_may_onboard_company?(company)
    company.new_record? || UpdateInvestor::LP_FIRM_TYPES.include?(company.entity_type)
  end

  # Is the company behind the email checked, and are a login's own error messages kept from the user? For an outside
  # advisor's prospect. Onboarding into a fund is as it always was.
  def guards_company?
    delegated? && for_interest?
  end

  # Says neither whose email it is nor what kind of company has it
  COMPANY_REFUSED = "can't be used to onboard this stakeholder. Use the investor's own email, or ask the firm to add them".freeze

  private

  # Deleted KYCs are not looked at, so deleting one (or an upload's data) frees its ref
  def ref_already_imported
    kyc = InvestorKyc.where(entity_id: entity.id, import_ref_id:).order(:id).first
    return if kyc.nil?

    # Named so a ref typed twice by mistake is noticed; an outside advisor is not told whose it is
    "Import Ref #{import_ref_id} was already imported#{" for #{kyc.investor_name}" unless delegated?}"
  end

  def kyc_required_notification_is_valid
    return unless notify_kyc_required? && kyc_required_notification_id.present?

    errors.add(:kyc_required_notification_id, "must be one of your company's KYC required notifications") unless kyc_required_notifications.exists?(id: kyc_required_notification_id)
  end

  # Checked here, not left to InvestorKyc: a fund user's KYC save skips the KYC's own validations
  # The wizard's topic boxes can be typed into, so the same check as the import's: a contact with topics
  # set gets only those, and a typo would quietly cut them off from every email. Only for a section that
  # is on - a hidden step's fields are still posted.
  def notification_topics_are_known
    { notification_topics: add_user, advisor_notification_topics: add_advisor }.each do |attribute, on|
      next unless on

      InvestorAccess.parse_notification_topics(public_send(attribute))
    rescue InvestorAccess::UnknownNotificationTopic => e
      errors.add(attribute, e.message.sub(/\AUnknown notification topic/, "has an unknown topic"))
    end
  end

  def esign_emails_are_valid
    return if esign_emails.blank?

    invalid = esign_emails.split(",").compact_blank.grep_v(URI::MailTo::EMAIL_REGEXP)
    errors.add(:esign_emails, "contains invalid email(s): #{invalid.join(', ')}") if invalid.any?
  end

  # Checked only with a commitment. Without one it is ignored like every other commitment field: the
  # wizard still posts a hidden step's fields when Add a commitment is switched off, so refusing it
  # would block a user who picked a template and then dropped the commitment.
  def commitment_template_is_the_funds
    return if commitment_template.blank? || !add_commitment
    return if fund.nil?

    found = commitment_template_documents.map { |t| t.name.downcase }
    missing = commitment_template_names.reject { |name| found.include?(name.downcase) }
    return if missing.empty?

    errors.add(:commitment_template, "#{missing.map { |n| "'#{n}'" }.to_sentence} #{missing.size == 1 ? 'is' : 'are'} not #{missing.size == 1 ? 'a commitment template' : 'commitment templates'} of #{fund.name}")
  end

  def advisor_firm_is_known
    return if advisor_entity_id.blank? || new_advisor_firm?

    errors.add(:advisor_entity_id, "is not a firm your company works with") if advisor_firm.nil?
  end

  # Never falls back to the primary email: that would give a login to an address the sheet did not ask for
  def row_names_the_users_email
    return unless @from_row
    return errors.add(:user_email, "can't be blank when a user is added") if user_email.blank?

    errors.add(:user_email, "is invalid") unless user_email.match?(URI::MailTo::EMAIL_REGEXP)
  end

  # New, or (a sheet row only) one the company already has under this very name and email
  def stakeholder_is_new
    return if reused_stakeholder

    DUPLICATE_MESSAGES.each do |attr, message|
      errors.add(attr, message) if errors[attr].none? && existing_stakeholder(attr)
    end
  end

  def form_type_matches_kyc_type
    return if form_type_id.blank?
    return if entity&.form_types&.exists?(id: form_type_id, name: kyc_class_name)

    errors.add(:form_type_id, "is not a #{kyc_type} KYC form")
  end

  def fund_is_ours
    return unless add_commitment && fund_id.present?

    errors.add(:fund_id, "is not one of your funds") if fund.nil?
  end

  # An outside advisor onboards only into a fund they hold Onboard on, always with a commitment (they see an LP
  # only through its commitment). Checked again by InvestorOnboard. Examples X2, X3, E5 — design.md#-authority-check
  def delegated_authority_is_held
    # An interest has its own check (interest_is_allowed)
    return if !delegated? || for_interest?

    errors.add(:add_commitment, "is required: you can see an LP only through its commitment") unless add_commitment
    return if fund_id.blank?

    target = entity.funds.find_by(id: fund_id)
    errors.add(:fund_id, "You can't onboard into #{target&.name || 'this fund'}") unless OnboardingAuthority.allowed?(current_user, target)
  end

  # An interest instead of a commitment: only from an outside advisor holding Onboard on that opportunity, deal or sale,
  # and only while it takes interests (OnboardingTarget.open?).
  def interest_is_allowed
    errors.add(:base, "Onboard into one fund, opportunity, deal or sale at a time") if add_commitment || fund_id.present? || prospect_kinds.many?
    # A tampered or stale id finds nothing here; the firm's own staff add an interest on the record's page
    return errors.add(prospect_kind.id_attribute, "is not one you can onboard into") if delegated_target.nil?

    errors.add(:base, "#{delegated_target.name} no longer takes interests") unless OnboardingTarget.open?(delegated_target)
  end

  # Checked again by InvestorOnboard on the company the stakeholder was really linked to
  def company_can_be_onboarded_by_an_advisor
    return if !guards_company? || primary_email.blank? || errors[:primary_email].any?

    company = Investor.new(entity:, investor_name: investor_name.to_s, primary_email:).find_or_build_investor_entity
    errors.add(:primary_email, COMPANY_REFUSED) unless self.class.advisor_may_onboard_company?(company)
  end

  def advisor_needs_commitment
    errors.add(:add_advisor, "needs a commitment: the advisor is given access to the commitment's fund") if add_advisor && !add_commitment && !for_interest?
  end

  # A brand new stakeholder has no contacts yet, so the email goes only to whoever this form adds. A reused one
  # may already have users to send it to.
  def notification_has_recipients
    return unless send_notification
    return if add_user || add_advisor || reused_stakeholder&.investor_accesses&.approved&.exists?

    errors.add(:send_notification, "needs someone to send it to: #{@from_row ? 'add a user' : 'add the primary email as a user'}, or add an advisor")
  end

  def adhoc_notification_is_valid
    return unless notify_adhoc?

    if add_commitment
      errors.add(:custom_notification_id, "must be one of the fund's ad-hoc KYC notifications") unless adhoc_notifications.exists?(id: custom_notification_id)
    else
      errors.add(:notification_kind, "Ad-hoc KYC notification is sent through a fund, so it needs a commitment")
    end
  end
end
