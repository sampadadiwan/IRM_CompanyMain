class FormType < ApplicationRecord
  include WithGridViewPreferences

  # These models can have multiple form types attached to them, so when we upload the data we cannot auto create the form types
  MULTIPLE_FORM_TYPES_ALLOWED = %w[CapitalCommitment InvestorKyc IndividualKyc NonIndividualKyc Offer Interest SupportAgent].freeze

  # The tag a new form type gets (FormTypesController#new) and the one the screens show for a blank tag
  DEFAULT_TAG = "Default".freeze

  # The form type a blank Form Tag means, among the form types of ONE kind (same name, same entity):
  #  - exactly one → that one, whatever its tag (nothing to choose)
  #  - several     → the one tagged Default
  #  - otherwise   → nil, and the caller decides (an import refuses the row; onboarding keeps its fallback)
  # Shared by the Excel imports (ImportUtil#form_type_without_tag) and Onboard Stakeholder
  # (InvestorOnboard#create_kyc), so a blank tag means the same form everywhere.
  def self.for_blank_tag(form_types)
    # Materialise once: the caller may pass a relation or an already-loaded array
    form_types = form_types.to_a
    # Only one form of this kind: a blank tag can only mean it
    return form_types.first if form_types.one?

    # Several: a blank tag means the Default one
    form_types.detect(&:default_tag?)
  end

  # True for the Default form type. tag is NOT NULL with a "Default" column default, so it is never blank;
  # the comparison ignores case and stray spaces from a hand-typed tag.
  def default_tag?
    tag.to_s.strip.casecmp?(DEFAULT_TAG)
  end

  belongs_to :entity

  validates :name, :tag, presence: true
  validates :name, length: { maximum: 255 }
  # Only enforce uniqueness if the form type is not in the multiple allowed list
  validates :name, uniqueness: { scope: :entity_id }, unless: ->(record) { MULTIPLE_FORM_TYPES_ALLOWED.include?(record.name) }
  validates :tag, length: { maximum: 50 }
  validate :step_labels_valid
  validates :tag, uniqueness: { scope: %i[entity_id name] }, allow_blank: true

  scope :with_deleted, -> { unscope(where: :deleted_at) }

  has_many :form_custom_fields, -> { order(position: :asc) }, inverse_of: :form_type, dependent: :destroy
  accepts_nested_attributes_for :form_custom_fields, reject_if: :all_blank, allow_destroy: true

  attr_accessor :reg_env

  before_save :add_regulatory_custom_fields, if: -> { reg_env.present? && FormCustomField::REGULATORY_FIELD_MODELS.include?(name) }

  # Calculation fields keep Ruby in meta_data, so only CapHive support (or a local environment) may submit one.
  # Used by Form Types › Edit and the custom fields side panel (openspec/changes/grid-columns-inline-settings — D14,
  # X16). Same rule FormTypesController#update applied inline before.
  # OWASP 2026-11 C2: the submitted field_type alone is not enough. A request that names an existing Calculation
  # field by id and leaves field_type out would otherwise rewrite its meta_data (Ruby) unchecked. So the stored
  # type of every submitted id counts too. The editor never renders Calculation fields for non-support users
  # (form_types/_form.html.erb, HIDDEN_FIELDS), so a genuine non-support save never names one.
  # @param fields [Array<Hash>] the submitted form_custom_fields_attributes
  # @param form_type [FormType, nil] the form type being edited, whose stored fields the ids refer to
  def self.calculation_change_allowed?(user, fields, form_type = nil)
    return true if user.support? || Rails.env.local?

    # A new or retyped field submitted as Calculation
    return false if fields.any? { |fcf| fcf["field_type"].to_s == "Calculation" }
    return true if form_type.nil?

    # C2 — an existing field that is stored as Calculation, whatever type the request claims
    submitted_ids = fields.filter_map { |fcf| fcf["id"].presence&.to_i }
    submitted_ids.empty? || !form_type.form_custom_fields.exists?(id: submitted_ids, field_type: "Calculation")
  end

  # M14 D18, X17, X18 — beside calculation_change_allowed?: a stored payout field (validation_rules["payout_field"]) may
  # be unmarked — or removed with _destroy — only by CapHive support. Marking and switching kind are allowed (the
  # model's payout_field_allowed checks where). One pluck of the submitted ids; the mark is found in Ruby.
  # @param fields [Array<Hash>] the submitted form_custom_fields_attributes
  def self.payout_field_change_allowed?(user, fields, form_type)
    return true if user.support? || form_type.nil?

    ids = fields.filter_map { |fcf| fcf["id"].presence&.to_i }
    return true if ids.empty?

    marked = form_type.form_custom_fields.where(id: ids).pluck(:id, :validation_rules)
                      .select { |_id, rules| rules.is_a?(Hash) && rules["payout_field"].present? }.to_set(&:first)
    fields.none? do |fcf|
      next false unless marked.include?(fcf["id"].presence&.to_i)

      (fcf.key?("payout_field") && fcf["payout_field"].blank?) || ActiveModel::Type::Boolean.new.cast(fcf["_destroy"])
    end
  end

  # Add the regulatory fields to the form type
  def add_regulatory_custom_fields
    # Skip if the form type is not one of the regulatory models
    return if FormCustomField::REGULATORY_FIELD_MODELS.exclude?(name)

    AddRegulatoryCustomFieldsService.new.add_custom_fields_to_form(self)
  end

  # Sometimes after we import data, we have custom fields which get imported
  # But there exists no custom form fields for the import - hence we can see it but not edit it.
  # This automatically sets up the custom form fields, given that custom fields have been imported into the record
  def self.save_cf_from_import(custom_field_headers, import_upload, form_type_id = nil)
    newly_created_cf = []
    if custom_field_headers.present?
      # Create the form type
      import_upload.form_type_names.each do |name|
        # We could get the rows imported from import_upload. However for KYCs, we could import Individual and Non Individual in the same file. So we need to create the appropriate custom fields for each form type
        imported_row_count = name.constantize.where(entity_id: import_upload.entity_id, import_upload_id: import_upload.id).count
        next unless imported_row_count.positive?

        # Find or create the form type
        if form_type_id.present?
          form_type = FormType.find(form_type_id)
        else
          # find the last one with the name
          form_type = FormType.where(name:, entity_id: import_upload.entity_id).last
          # or create it
          form_type ||= FormType.create(name:, entity_id: import_upload.entity_id)
        end

        custom_field_headers.each do |cfh|
          # Create the custom form fields for the form type
          cust_field_key = cfh
          name = FormCustomField.to_name(cust_field_key)
          next if form_type.form_custom_fields.exists?(name:)

          form_type.form_custom_fields.create(name:, field_type: "TextField", label: cust_field_key)
          newly_created_cf << cust_field_key
        end
      end
    end
    newly_created_cf
  end

  def dup_cf_names?
    uniq_fcfs = form_custom_fields.uniq(&:name)
    if uniq_fcfs.count == form_custom_fields.count
      false
    else
      dups = form_custom_fields - uniq_fcfs
      dups.each do |dup|
        dup.errors.add(:name, "cannot have duplicate names")
      end
      true
    end
  end

  def deep_clone(eid)
    # Check if entity already has this form type
    ftd = dup
    ftd.entity_id = eid
    form_custom_fields.order(position: :asc).each do |fcf|
      copy = fcf.dup
      # The copy keeps the source's fields as they are, even one named like a standard column
      # (FormCustomField#name_not_a_column refuses only new names people type)
      copy.skip_column_clash_check = true
      ftd.form_custom_fields << copy
    end
    ftd.save!

    ftd
  end

  # Ensure that all the models of this entity have the form type id set
  after_save :update_models
  # WithCustomField#setup_form_type reads the entity's form type once per request / job
  # (UnitOfWorkCache): a form type created or removed mid-way must be picked up by the next save
  after_save { UnitOfWorkCache.clear(:form_type) }
  after_destroy { UnitOfWorkCache.clear(:form_type) }
  # A rolled-back save must not leave its row cached (it no longer exists)
  after_rollback { UnitOfWorkCache.clear(:form_type) }
  def update_models
    cn = name.constantize
    # Some lists let a firm choose its columns but have no custom fields (compliance duties, task templates, ...):
    # their table has no form_type_id, so there is nothing to link
    return unless cn.column_names.include?("form_type_id")

    cn.where(entity_id:, form_type_id: nil).update_all(form_type_id: id)
    # We do not enforce the json_fields via the FormTypeJob anymore, its not required.
    # FormTypeJob.perform_later(id) unless self.name == "AccountEntry" # Dont run for AccountEntry as it has too many records
  end

  # Ensure that all the custom fields defined in the form type are present in the json_fields of the models
  # Called by FormTypeJob
  def ensure_json_fields
    cn = name.constantize
    cn.where(entity_id:).find_each(&:ensure_json_fields)
  end

  def model
    name.constantize
  end

  # Returns sorted integer list of extra step values (4–9) that have at least one visible, non-regulatory field.
  # Queries by enum name strings so behavior is consistent across Rails versions — pluck(:step) returns
  # enum name strings ("four", "five"...) in Rails 7.1+ rather than raw integers, so we normalise
  # the result back to integers before sorting to avoid alphabetical ordering ("eight" < "five" < "four"...).
  def extra_step_numbers
    extra_names = FormCustomField.steps.filter_map { |k, v| k if FormCustomField::EXTRA_STEP_RANGE.include?(v) }
    form_custom_fields
      .not_regulatory
      .visible
      .where(step: extra_names)
      .pluck(:step)
      .map { |s| s.is_a?(Integer) ? s : FormCustomField.steps[s.to_s] }
      .uniq
      .sort
  end

  # Strip blank values so saving the form with empty label fields doesn't store empty strings in JSON.
  def step_labels=(val)
    write_attribute(:step_labels, val.present? ? val.compact_blank.presence : nil)
  end

  # Step names shown in the KYC form's step tabs when the form type hasn't renamed them (step_labels "1"-"3",
  # "regulatory"). Extra steps 4-9 default to "More details". Admins rename any of them under Customize Forms ->
  # the form type -> Step Labels.
  KYC_STEP_DEFAULTS = {
    "1" => "Identity",
    "2" => "Address & Bank",
    "3" => "Documents & Other",
    "regulatory" => "Reporting Fields"
  }.freeze
  EXTRA_STEP_DEFAULT = "More details".freeze
  STEP_LABEL_KEYS = (%w[1 2 3 4 5 6 7 8 9] + ["regulatory"]).freeze
  STEP_LABEL_MAX = 40

  def kyc?
    %w[IndividualKyc NonIndividualKyc InvestorKyc].include?(name)
  end

  # The steps whose names this form type can change, with each one's default: every KYC step, or just the
  # extra steps 4-9 for other forms (their fixed steps are named in code)
  def renamable_steps
    extras = (4..9).to_h { |n| [n.to_s, EXTRA_STEP_DEFAULT] }
    return extras unless kyc?

    KYC_STEP_DEFAULTS.slice("1", "2", "3").merge(extras).merge(KYC_STEP_DEFAULTS.slice("regulatory"))
  end

  # The name set by the admin for a step key ("1".."9", "regulatory"), or nil
  def custom_step_label(key)
    (step_labels.presence || {})[key.to_s].presence
  end

  # Human-readable label for a given step integer (4–9).
  # Falls back to "Step N" when no label is configured in step_labels (column may be NULL in MySQL).
  def label_for_step(step_num)
    (step_labels.presence || {}).fetch(step_num.to_s, "Step #{step_num}")
  end

  def to_s
    if tag.blank?
      name
    else
      "#{name} - #{tag}"
    end
  end

  private

  def step_labels_valid
    return if step_labels.blank?

    unknown = step_labels.keys.map(&:to_s) - STEP_LABEL_KEYS
    errors.add(:step_labels, "has unknown steps: #{unknown.join(', ')}") if unknown.any?
    too_long = step_labels.select { |_, label| label.to_s.length > STEP_LABEL_MAX }.keys
    errors.add(:step_labels, "must be at most #{STEP_LABEL_MAX} characters (step #{too_long.join(', ')})") if too_long.any?
  end
end
