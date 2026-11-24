# The one-screen "Onboard Stakeholder" wizard: everything a fund team does to get a new LP a KYC
# to fill in — stakeholder, its login, a blank KYC, a commitment, the advisor on that commitment
# and the KYC email — collected in one form and saved together by InvestorOnboard.
#
# Not a table: the records it produces are ordinary Investor / InvestorAccess / InvestorKyc /
# CapitalCommitment / InvestorAdvisor rows, each saved through its own existing operation.
class InvestorOnboarding
  include ActiveModel::Model
  include ActiveModel::Attributes

  NOTIFICATION_KINDS = %w[kyc_required adhoc].freeze
  ADHOC_KYC_EMAIL_METHOD = "adhoc_kyc_notification".freeze

  attr_accessor :current_user

  # 1. Stakeholder
  attribute :investor_name, :string
  attribute :primary_email, :string
  attribute :category, :string
  attribute :tag_list, :string

  # 2. Login for the primary email
  attribute :add_user, :boolean, default: true
  attribute :first_name, :string
  attribute :last_name, :string
  attribute :call_code, :string
  attribute :phone, :string

  # 3. KYC
  attribute :kyc_type, :string, default: "Individual"
  attribute :form_type_id, :integer

  # 4. Commitment
  attribute :add_commitment, :boolean, default: false
  attribute :fund_id, :integer
  attribute :commitment_date, :date
  attribute :orig_folio_committed_amount, :decimal, default: 0
  attribute :unit_type, :string
  attribute :fund_close, :string
  attribute :folio_id, :string

  # 5. Investor advisor
  attribute :add_advisor, :boolean, default: false
  attribute :advisor_email, :string
  attribute :advisor_first_name, :string
  attribute :advisor_last_name, :string
  attribute :advisor_entity_name, :string

  # 6. Notification
  attribute :send_notification, :boolean, default: true
  attribute :notification_kind, :string, default: "kyc_required"
  attribute :custom_notification_id, :integer

  # Stripped, and blank becomes nil, so "  " is caught by the presence checks
  %i[investor_name primary_email first_name last_name advisor_email advisor_first_name advisor_last_name advisor_entity_name folio_id fund_close].each do |attr|
    define_method(:"#{attr}=") { |value| super(value.to_s.strip.presence) }
  end

  validates :investor_name, :primary_email, :category, presence: true
  validates :primary_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :tag_list, length: { maximum: 120 }
  validates :kyc_type, inclusion: { in: InvestorKyc.kyc_types.values }

  with_options if: :add_user do
    validates :first_name, :last_name, presence: true
    validates :phone, length: { maximum: 15 }
  end

  with_options if: :add_commitment do
    validates :fund_id, :commitment_date, :fund_close, presence: true
    validates :orig_folio_committed_amount, numericality: { greater_than_or_equal_to: 0 }
    validates :folio_id, presence: true, unless: -> { fund&.auto_folio_id? }
  end

  with_options if: :add_advisor do
    # Names are asked for every time, not only for a new advisor: whether an email already has a
    # login is not something this form reveals (see InvestorOnboardingsController#advisor_lookup)
    validates :advisor_email, :advisor_first_name, :advisor_last_name, :advisor_entity_name, presence: true
    validates :advisor_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  end

  validates :notification_kind, inclusion: { in: NOTIFICATION_KINDS }, if: :send_notification
  validate :form_type_matches_kyc_type
  validate :fund_is_ours
  validate :advisor_needs_commitment
  validate :notification_has_recipients
  validate :adhoc_notification_is_valid

  # Error messages use the wizard's own labels ("Folio ID can't be blank", not "Folio ...")
  ATTRIBUTE_LABELS = {
    investor_name: "Stakeholder name", form_type_id: "KYC form", fund_id: "Fund", folio_id: "Folio ID",
    orig_folio_committed_amount: "Amount", advisor_entity_name: "Advisor firm", custom_notification_id: "Notification",
    add_advisor: "Investor advisor", send_notification: "KYC email", notification_kind: "Notification"
  }.freeze

  def self.human_attribute_name(attr, options = {})
    ATTRIBUTE_LABELS[attr.to_sym] || super
  end

  def entity
    current_user&.entity
  end

  def fund
    return @fund if defined?(@fund) && @fund&.id == fund_id

    @fund = fund_id.present? && entity ? entity.funds.find_by(id: fund_id) : nil
  end

  def kyc_class_name
    kyc_type == "Non Individual" ? "NonIndividualKyc" : "IndividualKyc"
  end

  # [[label, id], ...] per KYC class, for the KYC step's form-type select. More than one row with
  # the same name is how an entity keeps several KYC forms (e.g. GIFT, Mauritius), told apart by tag.
  def kyc_form_type_options
    return {} unless entity

    entity.form_types.where(name: %w[IndividualKyc NonIndividualKyc]).order(:id).group_by(&:name).transform_values do |form_types|
      form_types.map { |ft| [ft.tag.presence || "Default", ft.id] }
    end
  end

  def investor_categories
    Investor.INVESTOR_CATEGORIES(entity)
  end

  def adhoc_notifications
    return CustomNotification.none unless fund

    fund.custom_notifications.enabled.where(email_method: ADHOC_KYC_EMAIL_METHOD)
  end

  def notify_kyc_required?
    send_notification && notification_kind == "kyc_required"
  end

  def notify_adhoc?
    send_notification && notification_kind == "adhoc"
  end

  private

  def form_type_matches_kyc_type
    return if form_type_id.blank?
    return if entity&.form_types&.exists?(id: form_type_id, name: kyc_class_name)

    errors.add(:form_type_id, "is not a #{kyc_type} KYC form")
  end

  def fund_is_ours
    return unless add_commitment && fund_id.present?

    errors.add(:fund_id, "is not one of your funds") if fund.nil?
  end

  def advisor_needs_commitment
    errors.add(:add_advisor, "needs a commitment: the advisor is given access to the commitment's fund") if add_advisor && !add_commitment
  end

  # A brand new stakeholder has no contacts yet, so the email goes only to whoever this form adds
  def notification_has_recipients
    return unless send_notification
    return if add_user || add_advisor

    errors.add(:send_notification, "needs someone to send it to: add the primary email as a user, or add an advisor")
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
