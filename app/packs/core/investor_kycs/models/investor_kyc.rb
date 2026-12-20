class InvestorKyc < ApplicationRecord
  include Workflowable

  # Auto-assignment rules may also test the form type, and offer every KYC form's custom fields.
  # Left out: identifiers (routing mistakes, not routing data), and the amounts rolled up from
  # commitments and remittances — always 0 when a KYC is created, the only time a rule is checked
  # (workflow-rule-condition-builder card 1)
  workflow_rule_fields extra: %w[form_type_id],
                       except: %w[PAN bank_account_number ifsc_code aba_routing_number address
                                  committed_amount call_amount collected_amount distribution_amount],
                       form_type_names: %w[IndividualKyc NonIndividualKyc InvestorKyc]

  # The KYC page shows a journey panel (investor-kyc-journey): open pages update live, and stalled
  # tasks remind the KYC's creator when that creator works for the fund (workflow_default_owner).
  has_journey

  STANDARD_COLUMNS = { "Investor; text-col" => "investor_name; text-col",
                       "Investing Entity; text-col" => "full_name; text-col",
                       "Type; text-col" => "kyc_type; text-col",
                       "Completed; text-col" => "completed_by_investor; text-col",
                       "Kyc Verified; text-col" => "verified; text-col",
                       "AML Status; text-col" => "aml_status; text-col",
                       "Expired; text-col" => "expired; text-col" }.freeze

  ONBOARDING_AGENT_REPORT_COLUMNS = {
    "Investor; text-col" => "investor_name; text-col",
    "Investing Entity; text-col" => "full_name; text-col",
    "Type; text-col" => "kyc_type; text-col",
    "Completed; text-col" => "completed_by_investor; text-col",
    "Kyc Verified; text-col" => "verified; text-col",
    "AML Status; text-col" => "aml_status; text-col",
    "Expired; text-col" => "expired; text-col",
    "Status; text-col" => "onboarding_status; text-col"
  }.freeze

  INVESTOR_TAB_STANDARD_COLUMNS = STANDARD_COLUMNS.except("Investor; text-col").freeze

  INVESTOR_STANDARD_COLUMNS = { "Entity; text-col" => "entity_name; text-col",
                                "Investing Entity; text-col" => "full_name; text-col",
                                "Type; text-col" => "kyc_type; text-col",
                                "Completed; text-col" => "completed_by_investor; text-col",
                                "Kyc Verified; text-col" => "verified; text-col",
                                "AML Status; text-col" => "aml_status; text-col",
                                "Expired; text-col" => "expired; text-col" }.freeze

  AML_STATUSES = %w[no_match potential_match].freeze

  SEBI_INVESTOR_CATEGORIES = %i[Internal Domestic Foreign Other].freeze

  SEBI_INVESTOR_SUB_CATEGORIES_MAPPING = {
    Internal: ["Sponsor", "Manager", "Directors/Partners/Employees of Sponsor", "Directors/Partners/Employees of Manager", "Employee Benefit Trust of Manager"],
    Domestic: ["Banks", "NBFCs", "Insurance Companies", "Pension Funds", "Provident Funds", "AIFs", "Other Corporates", "Resident Individuals", "Non-Corporate (other than Trusts)", "Trusts"],
    Foreign: ["FPIs", "FVCIs", "NRIs", "Foreign Others"],
    Other: ["Domestic Developmental Agencies/Government Agencies", "Others"]
  }.freeze
  # Reporting fields as per regulatory environment
  REPORTING_FIELDS = {
    sebi: {
      sebi_investor_category: { field_type: "Select",
                                meta_data: ",#{SEBI_INVESTOR_CATEGORIES.join(',')}",
                                label: "Investor Category",
                                js_events: "change->form-custom-fields#investor_category_changed" },
      sebi_investor_sub_category: { field_type: "Select",
                                    meta_data: SEBI_INVESTOR_SUB_CATEGORIES_MAPPING.values.flatten.join(","),
                                    label: "Investor Sub Category" }
    }
  }.freeze

  # Make all models searchable
  update_index('investor_kyc') { self if index_record?(InvestorKycIndex) }
  include WithCustomField
  include Trackable.new
  include WithFolder
  include ForInvestor
  include RansackerAmounts.new(fields: %w[collected_amount committed_amount call_amount distribution_amount])
  include WithFriendlyId
  include WithIncomingEmail
  include InvestorKycConcern
  include WithSupportAgent

  # The latest KycOnboardingAgent onboarding report. Other agents (note summarizer, doc extractor, …) also store
  # reports against this record, so the unfiltered support_agent_report may be any of them.
  has_one :kyc_onboarding_agent_report,
          -> { latest_only.joins(:support_agent).where(support_agents: { agent_type: "KycOnboardingAgent" }).order(id: :desc) },
          as: :owner, class_name: "SupportAgentReport", inverse_of: false
  # M14 — a change of account number / IFSC clears Bank Verified, unverifies, is recorded and needs a second
  # person (openspec/changes/archive/2026-11-10-bank-detail-change-controls, design card ②)
  include BankDetailChangeGuard

  belongs_to :investor
  # M28 — a KYC never moves to another investor (merges use update_all), and the investor it is
  # created for is in the KYC's firm. attr_readonly alone would drop the column from the UPDATE but
  # still run the callbacks (set_investor_name) with the other investor, so a change is refused too.
  # Tests M28-3, M28-4, M28-H3 — features/security/security_review_2026_10_medium.feature
  attr_readonly :investor_id

  # The KYC type and its form (which custom fields it has) are picked once, on the new KYC screen or by the New KYC
  # link, and frozen from the first save: the edit screen shows them greyed out, the policy drops them from an
  # update, and these two refuse a change from anywhere else (an import's Update Only row, a JSON call, a service).
  # The validation gives the error on a normal save; the before_update also stops save(validate: false), which
  # fund users' saves use. A KYC saved with no form at all may still get one, once (setup_form_type).
  validate :kyc_type_and_form_frozen, on: :update
  before_update :refuse_kyc_type_or_form_change
  validate(if: :will_save_change_to_investor_id?) do
    # An existing KYC: the investor cannot change
    next errors.add(:investor, "cannot be changed") if persisted?

    # A new KYC: its investor must be in the KYC's firm
    validate_parent_in_own_firm(:investor)
  end
  belongs_to :entity
  # These are the capital_commitments that are linked to this KYC
  has_many :capital_commitments

  has_many :funds, through: :capital_commitments
  has_many :capital_remittances, through: :capital_commitments
  has_many :capital_remittance_payments, through: :capital_commitments
  has_many :capital_distribution_payments, through: :capital_commitments
  has_many :account_entries, through: :capital_commitments
  has_many :fund_units, through: :capital_commitments

  # These are the expression_of_interests that are linked to this KYC
  has_many :expression_of_interests

  has_many :noticed_events, as: :record, dependent: :destroy, class_name: "Noticed::Event"

  has_many :aml_reports, dependent: :destroy
  # M14 ③ — the KYC's bank changes (awaiting / confirmed / replaced), written only by BankDetailChangeGuard
  has_many :bank_detail_changes, dependent: :destroy
  has_many :kyc_datas, dependent: :destroy
  # Document Checks runs of this KYC (results go with them)
  has_many :doc_check_runs, as: :record, dependent: :destroy

  scope :uncalled, -> { where('committed_amount_cents > call_amount_cents') }
  scope :due, -> { where('committed_amount_cents > collected_amount_cents') }
  scope :agreement_uncalled, -> { where('agreement_committed_amount_cents > call_amount_cents') }
  scope :agreement_overcalled, -> { where('agreement_committed_amount_cents <= call_amount_cents') }

  scope :verified, -> { where(verified: true) }
  scope :completed, -> { where(completed_by_investor: true) }
  scope :not_completed, -> { where(completed_by_investor: false) }
  scope :unverified, -> { where(verified: false) }
  scope :pending_investor, -> { where(submission_status: %w[link_sent draft_saved]) }
  # Exclusive end (...) — a KYC is valid THROUGH its expiry date, matching both
  # #expired? (expiry_date < today) and :not_expired (expiry_date >= today).
  # The old inclusive form counted a KYC expiring today as already expired.
  scope :expired, -> { where(expiry_date: ...Time.zone.today) }
  scope :not_expired, -> { where('expiry_date IS NULL OR expiry_date >= ?', Time.zone.today) }

  scope :for_investor, lambda { |user|
    joins(:investor).where('investors.investor_entity_id': user.entity_id).joins(entity: :investor_accesses).merge(InvestorAccess.approved_for_user(user))
  }

  # Do not call this with a user who is not an investor_advisor
  scope :for_investor_advisor, lambda { |user, across_all_entities: false|
    # We cant show them all the KYCs, only the ones for the funds they have been permissioned
    fund_ids = Fund.for_investor(user, across_all_entities:).distinct.pluck(:id)

    if across_all_entities && user.has_cached_role?(:investor_advisor)
      joins(investor: :investor_accesses, capital_commitments: :fund)
        .where(funds: { id: fund_ids })
        .merge(InvestorAccess.approved_for_user(user, across_all_entities:)).distinct
    else
      # Give access to all the KYCs for the investor, where he has investor_accesses approved
      # And the investor belongs to the same investor_entity as the user
      # and the fund is one of the funds they have been permissioned
      joins(:investor, capital_commitments: :fund)
        .where('investors.investor_entity_id=? and funds.id in (?)', user.entity_id, fund_ids)
        .joins(entity: :investor_accesses).merge(InvestorAccess.approved_for_user(user)).distinct
    end
  }

  enum :kyc_type, { individual: "Individual", non_individual: "Non Individual" }

  # The KYC form's Account Type choices when the firm has not set its own (EntitySetting#kyc_bank_account_types).
  # Kept exactly as the form always listed them (including the trailing space). Also read by the payout file format
  # page to map each type to Checking / Savings / Not ACH (distribution-payout-files, design card ①).
  DEFAULT_BANK_ACCOUNT_TYPES = ["Savings Account", "Current Account ", "Non-Resident Ordinary (NRO) Account",
                                "Non-Resident External (NRE) Account", "Foreign Bank Account", "Other"].freeze

  attribute :submission_status, :string, default: "not_sent"
  enum :submission_status, {
    not_sent: "not_sent",
    link_sent: "link_sent",
    draft_saved: "draft_saved",
    completed: "completed",
    verified: "verified"
  }, prefix: :submission

  include FileUploader::Attachment(:signature)

  attr_accessor :phone

  belongs_to :verified_by, class_name: "User", optional: true
  # CKYC 2.0: the registry person this KYC's PAN belongs to at this entity (design ④). Set on save from
  # the PAN; a KYC without a PAN has none.
  belongs_to :ckyc_identity, optional: true
  # CKYC 2.0 registrations sent from this KYC: an audit trail of what went to the registry, so a KYC
  # that sent one can't be deleted (assumption A38)
  has_many :ckyc_submissions, dependent: :restrict_with_error

  validates :kyc_type, :address, :full_name, :birth_date, :PAN, :bank_name, :bank_branch, :bank_account_type, :bank_account_number, :ifsc_code, presence: true

  validates :PAN, length: { maximum: 15 }
  validates :bank_account_number, :bank_account_type, length: { maximum: 40 }
  validates :ifsc_code, :agreement_unit_type, length: { maximum: 20 }
  validates :full_name, length: { maximum: 255 }
  normalizes :full_name, with: ->(full_name) { full_name.strip.squeeze(" ") }
  # Upper case so the KYC's PAN matches what CKYC/KRA store and return (see KycData's own PAN normalizer)
  normalizes :PAN, with: ->(pan) { pan.strip.upcase }
  validates :kyc_type, length: { maximum: 15 }
  validates :bank_name, length: { maximum: 100 }
  validates :bank_branch, length: { maximum: 255 }
  validates :bank_account_type, length: { maximum: 40 }
  validates :phone, length: { is: 10 }, allow_blank: true

  # kyc-aba-routing-number — the LP's US ABA routing number: optional (a wire payee has none), shown on US
  # deployments only (aba_routing_enabled?). "021 000 021" / "021-000-021" are stored as 021000021, then the
  # 9 digits and check digit are checked, as for the fund's own routing number on Payout File Format.
  ABA_INVALID_MESSAGE = "must be 9 digits with a valid check digit".freeze
  normalizes :aba_routing_number, with: ->(value) { AbaRouting.normalize(value) }
  validate :aba_routing_number_valid, if: -> { aba_routing_number.present? }
  # Fund users' saves and imports skip validations (save(validate: false) keeps half-filled KYCs savable), but a
  # wrong routing number is not "half-filled": refuse it on every save, with the same message
  # prepend: runs before the bank change guard, so a refused save never unverifies the KYC in memory
  before_save :refuse_invalid_aba_routing_number, prepend: true,
                                                  if: -> { will_save_change_to_aba_routing_number? && aba_routing_number.present? }

  # US deployments (CURRENT_SITE=US) show and accept the ABA routing number; India's screens never show it
  def self.aba_routing_enabled?
    ENV.fetch("CURRENT_SITE", "").strip.casecmp?("US")
  end

  # remove spaces in esign_emails
  normalizes :esign_emails, with: ->(v) { v&.gsub(/\s+/, '') }
  validate :esign_emails_must_be_valid, if: -> { esign_emails.present? }

  validate :birth_date_cannot_be_in_the_future
  def birth_date_cannot_be_in_the_future
    errors.add(:birth_date, "can't be in the future") if birth_date.present? && birth_date > Date.current
  end

  validate :check_required_file_type_custom_fields, if: -> { skip_cf_before_save != true }
  validate :sebi_investor_sub_category_hierarchy

  # Called by valid? (e.g. inside handle_errors) to surface required File custom-field errors even when
  # save(validate:false) was originally used. form_type may be nil on new records because setup_form_type
  # is a before_save callback, so we resolve the form type via type_from_kyc_type ourselves.
  def check_required_file_type_custom_fields
    missing_required_documents.each { |document_name| errors.add(:base, "#{document_name} can't be blank") }
  end

  # The required File custom fields (documents) this KYC has not uploaded, by document name
  #
  # @return [Array<String>]
  def missing_required_documents
    type_name = respond_to?(:type_from_kyc_type) ? (type_from_kyc_type || self.class.name) : self.class.name
    ft = form_type || entity&.form_types&.where(name: type_name)&.last
    return [] if ft.blank?

    # Values the fields' conditions are evaluated against (json_fields + kyc_type)
    condition_values = custom_field_condition_values
    ft.form_custom_fields.where(field_type: "File", required: true).order(:id).filter_map do |fcf|
      # A conditional File field is required only when its condition is met (the form hides it otherwise)
      next unless custom_field_condition_met?(fcf, condition_values)

      document_name = fcf.label.presence || fcf.name.humanize
      document_name unless documents.any? { |d| d.name == document_name }
    end
  end

  # The columns the model requires (validates ... presence: true): what a complete KYC must have filled in. Columns
  # only — belongs_to adds presence validators for investor / entity too, which a saved KYC always has. Read from the
  # reflections, not column_names, so loading the class needs no database
  REQUIRED_DETAIL_COLUMNS = validators.grep(ActiveRecord::Validations::PresenceValidator).flat_map(&:attributes).uniq
                                      .reject { |attribute| reflect_on_association(attribute) }.freeze

  # Required details still blank on this KYC, as the form labels them: the required columns, the required custom
  # fields shown on its form, and the required documents. Names only — no format checks, so an old value that
  # breaks a later rule does not count (R5). Read on the record in memory, so a save's own changes count.
  # Shown as "still missing" on the KYC page and enforced for the investor only (their Submit runs full validation).
  # Fund staff are never blocked by it: funds verify old KYCs as they stand, so Verify must not
  # check required details (product decision, Dec 2026 - do not add such a check).
  # Worked examples DK-1..DK-6 — docs/kyc_doc_extractor/extract_before_form_verify_on_save.md section 15
  #
  # @return [Array<String>] e.g. ["Address", "PAN", "Cancelled Cheque"]
  def missing_required_details
    # 1. The KYC's own required columns
    missing = REQUIRED_DETAIL_COLUMNS.select { |column| public_send(column).blank? }.map { |column| self.class.detail_label(column) }
    # 2. Required custom fields shown on its form (File fields are documents: step 3), as check_required_custom_fields
    if form_type.present?
      values = json_fields || {}
      missing += required_fields_for.reject { |fcf| fcf.field_type == "File" }.select { |fcf| values[fcf.name].blank? }.map(&:human_label)
    end
    # 3. Required documents not uploaded
    (missing + missing_required_documents).uniq
  end

  # A column's label as the form shows it: an all-capitals column (PAN, CIN) keeps its spelling — human_attribute_name
  # gives "Pan"
  def self.detail_label(attribute)
    name = attribute.to_s
    name.match?(/\A[A-Z0-9_]+\z/) ? name.tr("_", " ") : human_attribute_name(name)
  end

  # Lets an InvestorKyc custom field be conditional on the standard KYC Type field (condition_on
  # "kyc_type", e.g. params "Individual"), as the form does: kyc_type is a column, not in json_fields.
  def standard_condition_values
    { "kyc_type" => kyc_type }
  end

  def sebi_investor_sub_category_hierarchy
    json_fields["sebi_investor_category"] = json_fields["sebi_investor_category"]&.strip&.titleize
    json_fields["sebi_investor_sub_category"] = json_fields["sebi_investor_sub_category"]&.strip

    # Rule: category must exist if sub-category exists
    if json_fields["sebi_investor_sub_category"].present? && json_fields["sebi_investor_category"].blank?
      errors.add(:sebi_investor_category, "should be present to enter investor sub-category")
      return
    end

    # If category exists, validate it
    if json_fields["sebi_investor_category"].present?
      allowed_categories = SEBI_INVESTOR_CATEGORIES.map(&:to_s)
      unless allowed_categories.include?(json_fields["sebi_investor_category"])
        errors.add(:sebi_investor_category, "should be one of #{allowed_categories.join(', ')}")
        return
      end

      # Validate sub-category if present
      if json_fields["sebi_investor_sub_category"].present?
        allowed_sub_categories = SEBI_INVESTOR_SUB_CATEGORIES_MAPPING[json_fields["sebi_investor_category"].to_sym] || []
        errors.add(:sebi_investor_sub_category, "should be one of #{allowed_sub_categories.join(', ')}") unless allowed_sub_categories.include?(json_fields["sebi_investor_sub_category"])
      end
    end
  end

  # Customize form
  serialize :pan_verification_response, type: Hash
  serialize :bank_verification_response, type: Hash

  # Note this rollups work only where Fund and Entity currency are the same.
  monetize :committed_amount_cents, :collected_amount_cents, :agreement_committed_amount_cents,
           :call_amount_cents, :distribution_amount_cents, :uncalled_amount_cents, :other_fee_cents,
           with_currency: ->(i) { i.entity.currency }

  # Should be called only from SendKycFormJob
  # If not this leads to bugs where the InvestorKycNotification cannot be created when the kyc_type changes
  # @param outbox_message_id [Integer, nil] add-jarvis-outbox — the approved Outbox draft whose note the email shows
  def send_kyc_form(reminder: false, custom_notification_id: nil, outbox_message_id: nil)
    if send_kyc_form_to_user || reminder
      update_columns(submission_status: "link_sent", link_sent_at: Time.current) unless submission_completed? || submission_verified?
      # rubocop:enable Rails/SkipsModelValidations
      email_method = :notify_kyc_required
      msg = "Kindly update your KYC details for #{entity.name} by clicking on the button below"

      if reminder
        email_method = :kyc_required_reminder
        msg = "Reminder to kindly update your KYC details for #{entity.name} by clicking on the button below."
      end

      # Send notification to all the users who have access to this KYC
      notification_users.each do |user|
        InvestorKycNotifier.with(record: self, entity_id:, email_method:, msg:, user_id: user.id, custom_notification_id:, agent_outbox_message_id: outbox_message_id).deliver_later(user)
      end

      # Ensure the flag is set to false after sending the KYC form
      # rubocop:disable Rails/SkipsModelValidations
      if reminder
        update_columns(reminder_sent: true, reminder_sent_date: Time.zone.now, send_kyc_form_to_user: false)
      else
        update_column(:send_kyc_form_to_user, false)
      end
      # rubocop:enable Rails/SkipsModelValidations

      # update_columns skips callbacks, so tell the journey ("Send KYC form" is done) explicitly
      # Worked examples H3 — openspec/changes/investor-kyc-journey/design.md#worked-examples
      journey_progress!
    end
  end

  def notification_users
    investor.notification_users(with_tag: 'KYC').select do |user|
      # Check if the user has access to this KYC
      # For investor advisors, check if they have access to the kyc across all the entities they are advisors for
      across_all_entities = user.has_cached_role?(:investor_advisor)
      Rails.logger.debug { "Checking user: #{user.id} for KYC: #{id} across_all_entities: #{across_all_entities}" }
      policy = InvestorKycPolicy.new(user, self)
      policy.show?(across_all_entities:) ||
        # across_all_entities only sees user-level access rights, so an advisor who is a plain
        # contact on his OWN record was never matched. Plain show? is what the UI authorizes for
        # his current persona (for a non-advisor it is the same call, so skip it); the home-entity
        # check covers him while switched into a client (same rule as Investor#notification_users).
        # Neither exceeds what he can open.
        (across_all_entities && policy.show?) ||
        investor.visible_from_home_entity?(user, self)
    end
  end

  # SG1 — whether the recipient of a "Fill in KYC" link (ApplicationRecord.find_by_signed_id_for_user)
  # may still use it. The link goes to the investor's approved contacts (send_kyc_form,
  # request-updates), and the updates-requested email also reaches fund staff and advisors who can
  # see the KYC (notify_kyc), so:
  #   * an investor-side contact needs their InvestorAccess on this investor still approved — the
  #     signature alone kept the link open after the firm removed the access (SG1-X1);
  #   * anyone else needs to still be able to open the KYC in the app (InvestorKycPolicy#show?).
  # Worked example SG1 — docs/security/privilege_login_as_signed_links_fixes.md
  #
  # @param user [User] the link's recipient (already known to be active)
  # @return [Boolean]
  def shared_link_allowed_for?(user)
    # SG1-H1 — an approved contact of this KYC's investor
    return true if InvestorAccess.approved.exists?(investor_id:, user_id: user.id)
    # SG1-X1 — someone of the investor's own firm whose access is gone has no other way in
    return false if user.entity_id == investor&.investor_entity_id

    # Fund staff / advisors sent the updates-requested link: while the app would still show it
    InvestorKycPolicy.new(user, self).show?
  end

  def pan_card
    documents.where(owner_tag: "PAN").last&.file
  end

  def updated_notification(msg: nil)
    NotifyKycJob.perform_later(id, email_method: "notify_kyc_updated", msg: msg || "KYC updated for #{full_name}")
  end

  def updates_requested_notification(msg: nil)
    NotifyKycJob.perform_later(id, email_method: "notify_updates_requested", msg: msg || "Updates requested for KYC: #{full_name}")
  end

  # The investor's final submit, as distinct from updated_notification's "they changed something".
  # Routed through notify_kyc like the other two so all three share one recipient rule - this used
  # to be sent straight from InvestorKycsController with a recipient list of its own, which meant a
  # final submit fired both it and updated_notification, and investor advisors got only the latter.
  # The email itself ignores msg: (notify_kyc_submitted.html.erb always renders its own formatted
  # body); it is still passed so the in-app notification - which shares InvestorKycNotifier#message
  # with the email - has a non-blank body of its own.
  def submitted_notification(msg: nil)
    NotifyKycJob.perform_later(id, email_method: "notify_kyc_submitted", msg: msg || "KYC submitted by investor: #{full_name}")
  end

  # Shared by updated_notification, updates_requested_notification and submitted_notification (via
  # NotifyKycJob, which runs this off the request thread): notifies the entity's own employees and
  # any investor advisors holding a grant on the entity. Each recipient must pass
  # InvestorKycPolicy#show? - the same rule as the KYC list and page - so nobody is emailed a link
  # they will get "access denied" on. A KYC with no commitment yet is emailed only to those who can
  # see it - company admins and employees with Investor Kyc Read / Update (V5); there is no
  # separate onboarding fallback for other employees.
  # Worked examples V1-V11: openspec/changes/kyc-advisor-notification-delivery-fix/design.md#worked-examples
  # Deduplicated by user id across both loops, since a legacy advisor account with a nil
  # advisor_entity_id can appear in both.
  def notify_kyc(msg:, email_method:)
    notified_user_ids = Set.new

    entity.employees.not_investor_advisor_roles.active.each do |user|
      # enable_kycs is checked here as well as inside show? because show? lets a company admin
      # open any KYC without it, while the KYC emails need it for everyone (V6).
      if user.enable_kycs && InvestorKycPolicy.new(user, self).show?
        InvestorKycNotifier.with(record: self, entity_id:, email_method:, msg:, user_id: user.id).deliver_later(user)
        notified_user_ids << user.id
      else
        Rails.logger.debug { "Not sending KYC notification (#{email_method}) to user #{user.id} as they do not have enable_kycs permission or show access" }
      end
    end

    entity.investor_advisors.includes(:user).find_each do |investor_advisor|
      user = investor_advisor.user
      # A grant can outlive its user row, so skip rather than abort the job and lose every
      # remaining advisor's notification.
      next if user.nil? || notified_user_ids.include?(user.id)
      next unless user.active

      # The grant's enable_kycs, not user.enable_kycs: the latter reads whichever entity the
      # advisor is switched into right now, so a switched-out advisor would be emailed or not
      # depending on an unrelated entity's settings (V7, V9).
      next unless investor_advisor.permissions.enable_kycs? && entity.permissions.enable_kycs?
      next unless InvestorKycPolicy.new(user, self).show?

      InvestorKycNotifier.with(record: self, entity_id:, email_method:, msg:, user_id: user.id).deliver_later(user)
    end
  end

  after_save :sync_boolean_fields_from_status
  # Keeps completed_by_investor and verified booleans in sync with submission_status
  # so all existing scopes and code continue to work without change.
  def sync_boolean_fields_from_status
    expected_completed = submission_completed? || submission_verified?
    expected_verified  = submission_verified?
    updates = {}
    updates[:completed_by_investor] = expected_completed if completed_by_investor != expected_completed
    updates[:verified] = expected_verified if verified != expected_verified
    # rubocop:disable Rails/SkipsModelValidations
    update_columns(updates) if updates.any?
    # rubocop:enable Rails/SkipsModelValidations
  end

  # Addresses come in as CKYC / KRA text in capitals, often mixed with normal words ("SUBASH ROAD FALNA Falna, Opp
  # Sankeshwar Darshan Building"). Before save each word written in capitals becomes "Subash Road Falna"; words that
  # already have lower case are left alone; C/O, ADDRESS_ACRONYMS (NH, PIN, ...), the state / UT codes (RJ, UP, ...) and
  # digit-led words (4B, 306116) keep their capitals. IN (the country) and the codes AN, AS and OR are also English words,
  # so they stay capitals only as a whole comma-separated part of the address ("Pali, RJ, IN", "Lucknow, UP 226001").
  # US state codes follow that same rule ("NEWARK, NJ 07102").
  # Capitals are only rewritten in text that is at least partly typed in capitals, i.e. has a capitals word of 4+ letters
  # (ROAD, FLAT). Otherwise the short capitals were typed on purpose and stay: "12 MG Road, Bengaluru", "D109, MW".
  # Text that is all lower case is title-cased throughout. The backfill in
  # docs/operations/kyc_address_titleize_backfill.md uses the same method.
  STATE_CODES = %w[AP AR BR CG CH DD DL GA GJ HP HR JH JK KA KL LA LD MH ML MN MP MZ NL OD PB PY RJ SK TN TR TS UK UP WB].freeze
  ADDRESS_ACRONYMS = (%w[NH SH PO PIN II III IV] + STATE_CODES).freeze
  US_STATE_CODES = %w[AL AK AZ AR CA CO CT DE DC FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA
                      PR RI SC SD TN TX UT VT VA WA WV WI WY].freeze
  # Kept only as a whole comma-separated part: many are also words or initials (IN, OR, ME, OK)
  POSITIONAL_ADDRESS_CODES = (%w[AN AS IN OR] | US_STATE_CODES).freeze
  TYPED_IN_CAPITALS = /(?<![[:alnum:]'’])[[:upper:]]{4,}(?![[:alnum:]])/
  before_save :titleize_addresses, if: -> { will_save_change_to_address? || will_save_change_to_corr_address? }

  def self.titleize_address(text)
    return text if text.blank?

    all_lower = text == text.downcase
    return text unless all_lower || text.match?(TYPED_IN_CAPITALS)

    text.gsub(%r{(?:C/O|[[:alnum:]'’]+)}i) do |word|
      next "C/O" if word.casecmp?("C/O")
      next word if keep_address_capitals?(word, Regexp.last_match)
      next word.downcase if word.match?(/\A\d+(ST|ND|RD|TH)\z/i) && word == word.upcase
      next word if word.match?(/\A\d/)
      next word unless all_lower || word == word.upcase

      word.downcase.sub(/[[:alpha:]]/, &:upcase)
    end
  end

  def self.keep_address_capitals?(word, match)
    return false unless word == word.upcase
    return true if ADDRESS_ACRONYMS.include?(word)

    POSITIONAL_ADDRESS_CODES.include?(word) && match.pre_match.match?(/,\s*\z/) && match.post_match.match?(/\A\s*(?:,|\z|\d)/)
  end

  def titleize_addresses
    self.address = self.class.titleize_address(address)
    self.corr_address = self.class.titleize_address(corr_address)
  end

  before_save :set_investor_name
  before_save :assign_ckyc_identity, if: -> { new_record? || will_save_change_to_PAN? || will_save_change_to_kyc_type? || ckyc_identity_id.nil? }
  def set_investor_name
    self.type = type_from_kyc_type
    Rails.logger.debug { "self.type: #{type}" }
    self.investor_name = investor.investor_name
  end

  def due_amount
    call_amount - collected_amount + other_fee
  end

  def uncalled_amount
    custom_committed_amount - call_amount
  end

  def type_from_kyc_type
    "#{kyc_type.titleize.delete(' ')}Kyc" if kyc_type.present?
  end

  # The frozen attributes this save would change on an existing KYC: the KYC type (and so the STI type), and the
  # form - a form replacing another one, not a first form for a KYC that had none
  def frozen_type_and_form_changes
    changes = []
    changes << :kyc_type if will_save_change_to_kyc_type?
    changes << :form_type if will_save_change_to_form_type_id? && form_type_id_in_database.present?
    changes
  end

  private

  def kyc_type_and_form_frozen
    frozen_type_and_form_changes.each { |attr| errors.add(attr, "cannot be changed once the KYC is saved") }
  end

  # before_update: runs after the before_save callbacks, so kyc_type and form_type_id are final here
  def refuse_kyc_type_or_form_change
    changed = frozen_type_and_form_changes
    return if changed.empty?

    kyc_type_and_form_frozen
    Rails.logger.info { "InvestorKyc #{id}: refused a change to #{changed.join(', ')} (frozen after the first save)" }
    throw :abort
  end

  public

  # Replaces WithCustomField#setup_form_type (before_save) for KYCs. That one looks the form type up by
  # self.class.name - but the screens and services build a new KYC as the base class (InvestorKyc.new(params)),
  # and `type` only becomes IndividualKyc / NonIndividualKyc in set_investor_name. So a new Individual KYC saved
  # without a form type got the firm's last generic "InvestorKyc" form (from before the Individual / Non
  # Individual split) and its custom fields, never its own type's Default form.
  # Order: the KYC type's Default form (FormType.for_blank_tag: the only one, or the one tagged Default), else its
  # last one (what IndividualKyc.new got before), else the generic InvestorKyc one for a firm without per-type forms.
  def setup_form_type
    # A form already chosen (Form select, the KYC list's per-form New links, an import's Form Tag) is kept
    return if form_type
    return if entity.nil?

    # The KYC's own type, from kyc_type - not the Ruby class, which is still InvestorKyc on a new record
    kyc_class = type_from_kyc_type || self.class.name
    lookup = -> { kyc_form_type_lookup(kyc_class) }
    # Bulk saves (imports) ask this once per row: read once per request / job, as the concern does. Same
    # :form_type namespace, so saving a FormType clears it too (FormType after_save); the extra "kyc_default"
    # key part keeps it apart from the concern's plain by-class-name answer for the same class name.
    self.form_type = entity.persisted? ? UnitOfWorkCache.memo(:form_type, entity_id, "kyc_default", kyc_class, &lookup) : lookup.call
  end

  # The firm's form for a KYC type: its Default (the only one, or the one tagged Default), else its last, else the
  # generic InvestorKyc one of a firm without per-type forms. Shared by setup_form_type and the registry fields.
  def kyc_form_type_lookup(kyc_class)
    own_forms = entity.form_types.where(name: kyc_class).order(:id).to_a
    FormType.for_blank_tag(own_forms) || own_forms.last || entity.form_types.where(name: "InvestorKyc").last
  end

  def custom_committed_amount
    agreement_committed_amount_cents.positive? ? agreement_committed_amount : committed_amount
  end

  def folder_path
    base = investor&.folder_path || "KYC"
    label = full_name.presence || investor&.investor_name || "Unknown"
    "#{base}/KYC-#{id_or_random_int}/#{label.delete('/')}"
  end

  def investor_signatories
    esign_emails&.split(",")&.map(&:strip)
  end

  def to_s
    full_name || investor_name
  end

  # workflow_display_name uses Workflowable default (to_s → full_name || investor_name).
  # workflow_url uses Workflowable default (investor_kyc_path).
  # Override workflow_attachable_files: documents are polymorphically linked, not a direct association.
  def workflow_attachable_files
    Document.where(owner: self).to_a
  end

  # Who is reminded about a stalled journey task when the step names no owner: the creator, but only
  # when they work for the fund — an investor who created their own KYC must never get reminders
  # about the fund's tasks (design Decision 10).
  # Worked examples E23 — openspec/changes/investor-kyc-journey/design.md#worked-examples
  def workflow_default_owner
    creator = super
    creator if creator && creator.entity_id == entity_id
  end

  def enable_kyc
    investor.investor_entity.permissions.set(:enable_kycs)
    investor.investor_entity.save
  end

  def generate_aml_report(user_id)
    GenerateAmlReportJob.perform_later(id, user_id) if id.present? && full_name.present?
  end

  # { investor_kyc_id => when its newest AML report PDF was generated } for the KYCs in kyc_scope,
  # in one grouped query (used by the KYC xlsx download's "Last AML Report Generated" column).
  #
  # Why the Document and not the AmlReport: a re-run re-uses the same AmlReport row
  # (GenerateAmlReportJob find_or_create_by) and AmlReportAsyncDownloadJob files each finished
  # report as a new Document owned by it, so the newest Document's created_at is the time the
  # report was produced. aml_reports.updated_at is not: every IDFy poll saves the row, including
  # failed and still-in-progress runs that never produced a report.
  # Covers additional-name reports (custom_name) too — they are AmlReports of the same KYC.
  # Driven from aml_reports so the large documents table is only reached via its owner index;
  # the join repeats paranoia's deleted_at filter because a raw join skips the default scope.
  def self.last_aml_report_generated_at(kyc_scope)
    # unscope(:order): the list is DISTINCT, and MySQL rejects an ORDER BY column outside a DISTINCT select list
    AmlReport.where(investor_kyc_id: kyc_scope.unscope(:order).select(:id))
             .joins("INNER JOIN documents ON documents.owner_type = 'AmlReport' AND documents.owner_id = aml_reports.id AND documents.deleted_at IS NULL")
             .group(:investor_kyc_id)
             .maximum("documents.created_at")
  end

  # Lets a fund manually correct an AML status set by the automated IDFy check (e.g. a false
  # positive from a name match). Once overridden, AmlReportAsyncDownloadJob stops auto-writing
  # aml_status so a later IDFy run can't silently revert the decision.
  def override_aml_status!(status:, reason:)
    self.audit_comment = reason
    assign_attributes(aml_status: status, aml_manual_override: true, aml_override_reason: reason)
    save(validate: false)
  end

  def full_name_has_changed?
    full_name.present? && saved_change_to_full_name?
  end

  def expired?
    expiry_date ? expiry_date < Time.zone.today : false
  end

  # U4: the KYC fields a CKYC/KRA answer can fill, with each field's label and KycData reader.
  REGISTRY_FIELDS = {
    full_name: ["Name", :full_name],
    address: ["Permanent address", :perm_address],
    corr_address: ["Correspondence address", :corr_address]
  }.freeze

  # U7: the registries' email and phone have no KYC column, so they are kept in custom fields named after their
  # source - kra_email, kra_phone, ckyc_email, ckyc_phone (labels "KRA Email", ...) - so it is clear where each
  # value came from and neither registry overwrites the other.
  REGISTRY_CONTACT_FIELDS = {
    email: ["Email", :email],
    phone: ["Phone", :phone_from_response]
  }.freeze

  def self.registry_contact_field_name(source, field)
    "#{source}_#{field}"
  end

  # Used to tell whether a registry value differs from the KYC's in more than case/punctuation
  def self.comparable_registry_value(value)
    value.to_s.downcase.gsub(/[^a-z0-9]/, "")
  end

  # Copies the picked source's value into each field. picks: { "full_name" => "kra" | "ckyc" | "current" };
  # sources: { "kra" => KycData, "ckyc" => KycData }. "current", an unknown source or a value the
  # registry didn't return leaves the field as it is.
  def assign_registry_fields(picks, sources, user, pan_image_from: nil)
    REGISTRY_FIELDS.each do |field, (_label, reader)|
      source = sources[picks[field.to_s].to_s]
      value = source&.public_send(reader)
      public_send("#{field}=", value) if value.present?
    end
    copy_registry_contacts(sources)
    attach_registry_pan_image(pan_image_from, user) if pan_image_from
  end

  # Copies each source's email and phone into its own custom fields, creating the field on the KYC's form
  # type the first time so it shows on the KYC form and page. Values the registry didn't return are skipped.
  def copy_registry_contacts(sources)
    self.json_fields ||= {}
    sources.each do |source, kyc_data|
      REGISTRY_CONTACT_FIELDS.each do |field, (label, reader)|
        value = kyc_data&.public_send(reader).presence
        next unless value

        name = InvestorKyc.registry_contact_field_name(source, field)
        ensure_registry_custom_field(name, "#{source.upcase} #{label}", source.upcase)
        json_fields[name] = value
      end
    end
  end

  # Reads the extraction results stored by KycDocExtractorAgent.
  # @return [Array<Hash>] per-field extraction results with status, XV, and freshness data
  def extraction_results
    json_fields&.dig("extraction_results") || []
  end

  # Writes extraction results into json_fields without overwriting other keys.
  # @param value [Array<Hash>] per-field extraction results
  def extraction_results=(value)
    self.json_fields ||= {}
    json_fields["extraction_results"] = value
    json_fields_will_change!
  end

  def ensure_registry_custom_field(name, label, registry)
    target = form_type || entity.form_types.where(name: self.class.name).last
    return if target.nil? || target.form_custom_fields.exists?(name:)

    create_registry_custom_field(target, name, label,
                                 help_text: "Copied from #{registry} when its data was selected for this KYC")
  end

  def create_registry_custom_field(target, name, label, help_text:, filter: false, read_only: false)
    target.form_custom_fields.create(name:, label:, field_type: "TextField", help_text:,
                                     position: target.form_custom_fields.maximum(:position).to_i + 1,
                                     filter_in_search: filter, read_only:)
  end

  # kyc-registry-status-filters: the latest CKYC and KRA answers for this KYC's PAN, kept as four read-only custom
  # fields so the KYC list can filter and save reports by them (the fields have Show in filter ticked).
  REGISTRY_STATUS_FIELDS = {
    "ckyc_status" => ["CKYC Status", "CKYC"], "ckyc_number" => ["CKYC Number", "CKYC"],
    "kra_status" => ["KRA Status", "KRA"], "kra_app_no" => ["KRA Number", "KRA"]
  }.freeze

  # Recomputes the four fields from the KYC's current-PAN lookups (ckyc_data / kra_data), not from whichever row
  # was just saved: after a PAN change or a deleted lookup the old answer must go (H1-H4, E3-E6, E12).
  # Written with update_columns, not save: a verified KYC stays as it is and none of the KYC callbacks run (E6).
  # The values are only written when they changed, and the fields (and a default form type, H8, E13) are only
  # created once there is a value to show, so a KYC that was never looked up gets neither.
  def sync_registry_fields
    return unless persisted?

    # ckyc_data / kra_data query on every call, and this runs after every lookup save: read each once
    ckyc = ckyc_data
    kra = kra_data
    values = { "ckyc_status" => ckyc&.registry_status, "ckyc_number" => ckyc&.registry_number,
               "kra_status" => kra&.registry_status, "kra_app_no" => kra&.registry_number }
    return if values.all? { |key, value| json_fields[key].presence == value }

    ensure_registry_status_fields if values.values.any?
    update_columns(json_fields: json_fields.merge(values).compact) # rubocop:disable Rails/SkipsModelValidations
  end

  # The callbacks' version: a failed copy never fails the lookup or the KYC save it rode on (X2)
  def sync_registry_fields_safely
    sync_registry_fields
  rescue StandardError => e
    Rails.logger.error("Registry fields not copied for InvestorKyc #{id}: #{e.class}: #{e.message.truncate(200)} #{Rails.backtrace_cleaner.clean(e.backtrace.to_a).first(4).join(' <- ')}")
  end

  # The four fields on the KYC's form type, found or created. A fund with no form type for this kind of KYC
  # (IndividualKyc, NonIndividualKyc) gets a default one (H8, E13, E7, E14). Fields already there are left as they are.
  def ensure_registry_status_fields
    kyc_class = type_from_kyc_type || self.class.name
    target = form_type || kyc_form_type_lookup(kyc_class) || entity.form_types.create!(name: kyc_class)
    existing = target.form_custom_fields.where(name: REGISTRY_STATUS_FIELDS.keys).pluck(:name)
    REGISTRY_STATUS_FIELDS.except(*existing).each do |name, (label, registry)|
      create_registry_custom_field(target, name, label, filter: true, read_only: true,
                                                        help_text: "Copied from #{registry} after each lookup")
    end
    update_columns(form_type_id: target.id) if form_type_id.blank? # rubocop:disable Rails/SkipsModelValidations
  end

  # X3: only a lookup writes these four. The KYC form permits any custom field key (properties: {}), so a posted or
  # imported value is put back to what is stored; the lookup's own write (sync_registry_fields) skips callbacks.
  before_save :keep_registry_status_fields, if: :will_save_change_to_json_fields?
  def keep_registry_status_fields
    stored = new_record? ? {} : InvestorKyc.where(id:).pick(:json_fields)
    stored = {} unless stored.is_a?(Hash)
    REGISTRY_STATUS_FIELDS.each_key do |key|
      stored[key].nil? ? json_fields.delete(key) : json_fields[key] = stored[key]
    end
  end

  # E5: a corrected PAN on the KYC has no lookup yet, so the old answer is cleared. Not on create: nothing is looked up yet.
  after_save :sync_registry_fields_safely, if: -> { saved_change_to_PAN? && !previously_new_record? }

  # "Select CKYC Data" / "Select KRA Data": every field from one source, plus its PAN card image
  def assign_kyc_data(kyc_data, user)
    picks = REGISTRY_FIELDS.keys.to_h { |field| [field.to_s, kyc_data.source] }
    assign_registry_fields(picks, { kyc_data.source => kyc_data }, user, pan_image_from: kyc_data)
  end

  # Saves the registry's PAN card image (CKYC only returns images) as an "Upload Pan Card" document
  def attach_registry_pan_image(kyc_data, user)
    kyc_data.get_image_data.each do |image_data|
      imgtype = image_data['image_type']
      next unless imgtype.to_s.casecmp?("pan")

      extension = image_data['type'].to_s.downcase
      extension = "png" unless %w[jpg jpeg png pdf].include?(extension)
      file_name = "#{kyc_data.source.upcase}Data-#{id}-#{full_name.to_s.delete('/')}-#{imgtype}.#{extension}"
      file_path = "tmp/#{file_name}"
      begin
        Rails.root.join(file_path).binwrite(Base64.decode64(image_data['data']))
        Document.create!(name: "Upload Pan Card", entity_id:, owner: self, user:, file: File.open(file_path, "rb"))
      rescue StandardError => e # caught as kyc can have improper base64 data
        Rails.logger.error { "Error while uploading file #{file_name} #{e.message}" }
      ensure
        FileUtils.rm_f(file_path)
      end
    end
  end

  def remove_images
    # remove attached image documents from kyc data
  end

  def commitment_pending
    committed_amount - collected_amount
  end

  def total_fund_units
    # Find all the committments this kyc is tied to
    entity.fund_units.joins(capital_commitment: :investor_kyc).where("investor_kycs.id=?", id).sum(:quantity)
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[PAN full_name investor_name kyc_type address bank_name bank_branch bank_account_type bank_account_number ifsc_code birth_date verified completed_by_investor expiry_date collected_amount committed_amount call_amount distribution_amount docs_completed created_at aml_status submission_status ckyc_state kra_state].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[capital_commitments investor funds support_agent_report]
  end

  # The form types whose "Show in filter" fields filter the KYC list: a KYC's form is named after its kind
  # (WithCustomFieldFilter), so the registry fields on an Individual or Non Individual form are found (H5-H7, E8, E14)
  def self.custom_field_form_type_names
    %w[InvestorKyc IndividualKyc NonIndividualKyc]
  end

  def self.ransackable_scopes(_auth_object = nil)
    %i[verified expired not_expired due]
  end

  # kyc-registry-status-filters: the New KYC menu's CKYC / KRA shortcuts (ckyc_state / kra_state: done, failed, other). One list per group, here, so the filter and the tests agree;
  # a status in no list is "not done", never "done" or "failed" (E17).
  CKYC_DONE = %w[Success].freeze
  CKYC_FAILED = ["Failed", "Send OTP Failed", "OTP Failed", "Face Check Failed", "Unavailable"].freeze
  # Starts with, so "Validated" and "Validated (held by NDML)" count and "Registered ..." does not (E16)
  KRA_DONE_PREFIX = "Validated".freeze
  KRA_FAILED = ["Failed", "Not Configured", "Unavailable"].freeze

  # H10-H13 the groups, E16 Registered is not done, E17 a new status is not done, E20 an unknown group lists nothing.
  # A ransacker (not a scope) so the filter panel draws the shortcut as a row and counts it, and a saved report reopens
  # with the row. The value is done | failed | other; the menu's links are "equals done", "equals failed" and
  # "does not equal done" (Not done = everything but done, Failed included). The CASE gives a blank status (NULL) the
  # value "other" inside the database, so "does not equal" lists the never-looked-up KYCs, which a text "does not
  # contain" would drop.
  def self.registry_state_node(table, key, failed)
    value = WithCustomField.json_value_node(table, key)
    Arel::Nodes::Case.new
                     .when(yield(value)).then(Arel::Nodes.build_quoted("done"))
                     .when(value.in(failed)).then(Arel::Nodes.build_quoted("failed"))
                     .else(Arel::Nodes.build_quoted("other"))
  end

  ransacker(:ckyc_state) { |parent| registry_state_node(parent.table, "ckyc_status", CKYC_FAILED) { |value| value.in(CKYC_DONE) } }
  ransacker(:kra_state) { |parent| registry_state_node(parent.table, "kra_status", KRA_FAILED) { |value| value.matches("#{KRA_DONE_PREFIX}%") } }

  def face_value_for_redemption(start_date: nil, end_date: nil)
    cdp = capital_distribution_payments
    cdp = cdp.where(payment_date: start_date..) if start_date.present?
    cdp = cdp.where(payment_date: ..end_date) if end_date.present?
    Money.new(cdp.sum(:cost_of_investment_cents), entity.currency)
  end

  def self.cleanup_zeros(ent)
    ent.investor_kycs.each do |kyc|
      kyc.properties.each do |name, val|
        kyc.properties.delete(name) if val == "0"
      end
      kyc.save(validate: false)
    end
    nil
  end

  # In some cases the agreement_unit_type is specified in the KYC, before a commitment is created.
  # And we need the corresponding fund unit setting (for document generation), from any fund in the entity. This is for Angel Funds only. For other funds, the agreement_unit_type is not used.
  def agreement_unit_setting
    entity.funds.first.fund_unit_settings.where(name: agreement_unit_type).first
  end

  # The CKYC identity for this KYC's entity + PAN (created on first use). Only in the India region,
  # where CKYC exists (D12); identities are cheap rows, so every KYC with a PAN gets one.
  # Nothing unless CKYC 2.0 runs (CKYC_VERSION=2, restore-ckyc-1-0 E14).
  def assign_ckyc_identity
    return unless Ckyc.v2?

    self.ckyc_identity = CkycConnection.india_region? ? CkycIdentity.for(self) : nil
  end

  # The identity, linking one now when this KYC was saved before CKYC 2.0 and has none yet. Writes:
  # call it only from POSTs and jobs. Pages use ckyc_identity_found.
  def ckyc_identity!
    return ckyc_identity if ckyc_identity || !Ckyc.v2? || !CkycConnection.india_region?

    identity = CkycIdentity.for(self)
    return if identity.nil?

    # Only the link: a full save would re-run every KYC callback on a POST that isn't editing the KYC
    update_column(:ckyc_identity_id, identity.id) if persisted? # rubocop:disable Rails/SkipsModelValidations
    self.ckyc_identity = identity
  end

  # Read-only: the linked identity, or the one already holding this KYC's PAN
  def ckyc_identity_found
    ckyc_identity || CkycIdentity.existing_for(self)
  end

  # Whether CKYC can know this KYC's PAN at all
  def ckyc_pan? = CkycIdentity.pan_shaped?(self.PAN)

  def ckyc_data
    kyc_datas.ckyc.where(PAN: KycData.normalize_value_for(:PAN, self.PAN)).last
  end

  def kra_data
    kyc_datas.kra.where(PAN: KycData.normalize_value_for(:PAN, self.PAN)).last
  end

  # Whether CKYC/KRA actually returned data for this KYC. ckyc_data/kra_data find the lookup's row as soon as
  # a lookup starts (it is saved before the registry is called), so they are also there for a lookup that
  # was abandoned at the OTP, found several records, or failed: those don't count as done.
  def ckyc_downloaded?
    ckyc_data&.usable_response? || false
  end

  def kra_downloaded?
    kra_data&.usable_response? || false
  end

  def registry_data_downloaded?
    ckyc_downloaded? || kra_downloaded?
  end

  # An investor can't replace an already-filled name/address with CKYC/KRA data (the fund's team can)
  def registry_fill_locked_for?(user)
    user&.curr_role_investor? && kyc_data_fields_populated
  end

  # A KYC starts with the investor's own name as its name (InvestorKycsController#new, a KYC the fund sends), so
  # that name alone is not one the investor filled in: only a different name, or an address, counts
  def kyc_data_fields_populated
    normalized_full_name = full_name.to_s.strip.squeeze(" ")
    investor_name = investor&.investor_name.to_s.strip.squeeze(" ")
    name_filled = normalized_full_name.present? && normalized_full_name.casecmp(investor_name) != 0
    name_filled || address.present? || corr_address.present?
  end

  def pan=(value)
    self.PAN = value.strip if value.present?
  end

  def pan
    self.PAN
  end

  private

  # kyc-aba-routing-number — 9 digits whose weighted sum passes the ABA check digit (AbaRouting.valid?)
  def aba_routing_number_valid
    errors.add(:aba_routing_number, ABA_INVALID_MESSAGE) unless AbaRouting.valid?(aba_routing_number)
  end

  # The same check when the save skipped validations: stop the save and say why
  def refuse_invalid_aba_routing_number
    return if AbaRouting.valid?(aba_routing_number)

    errors.add(:aba_routing_number, ABA_INVALID_MESSAGE)
    throw(:abort)
  end
end
