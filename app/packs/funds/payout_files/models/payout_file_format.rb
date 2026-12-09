# frozen_string_literal: true

# ① A fund's one payout file format: NACHA (US ACH, USD funds only) or the bank's own Excel/CSV template, and its
# second-person confirmation state (② — awaiting until another approver confirms, then active).
# openspec/changes/distribution-payout-files/design.md (cards ① and ②, D1, D3, D4)
# Worked examples H1–H4, H7, H9, E1–E10, E17–E21, X1–X8, X17–X19 —
# openspec/changes/distribution-payout-files/business-rules.md
class PayoutFileFormat < ApplicationRecord
  KINDS = %w[nacha bank_template].freeze
  STATUSES = %w[awaiting active].freeze
  # What each firm account type is paid as in a NACHA file: 22 = checking credit, 32 = savings credit, none = left out
  ACCOUNT_CHOICES = %w[checking savings none].freeze
  # The settings whose change needs a second approver (D3). Status and maker/confirmer columns are not settings.
  SETTINGS = %w[kind bank_routing_number bank_name company_id company_name entry_description routing_source
                account_type_map offset_debit offset_account_number template_data header_row column_mappings].freeze
  TEMPLATE_ONLY = %w[template_data header_row column_mappings].freeze
  NACHA_ONLY = %w[bank_routing_number bank_name company_id company_name entry_description routing_source account_type_map
                  offset_debit offset_account_number].freeze
  # How the confirm popup and the audit names each setting
  SETTING_LABELS = { "kind" => "Format", "bank_routing_number" => "Bank routing number", "bank_name" => "Bank name",
                     "company_id" => "Company ID", "company_name" => "Company name",
                     "entry_description" => "Entry description", "routing_source" => "Routing number field",
                     "account_type_map" => "Account types", "offset_debit" => "Balancing debit",
                     "offset_account_number" => "Fund account number", "template_data" => "Bank template",
                     "header_row" => "Header row", "column_mappings" => "Columns" }.freeze
  IFSC_SOURCE = "ifsc_code"
  FIELD_SOURCE_PREFIX = "field:"
  USD_ONLY_MESSAGE = "NACHA files are for US dollar payments only"
  ROUTING_SOURCE_MESSAGE = "must be the IFSC/SWIFT box or a bank-code payout field"

  # D7 — the bank's own sample template (bank template formats), stored as uploaded
  include FileUploader::Attachment(:template)

  MAX_MAPPINGS = 60
  # A spreadsheet's widest column (XFD)
  MAX_COLUMN_INDEX = 16_383

  # H4 — the fund's own account number is kept encrypted; its audit shows that it changed, never the value
  encrypts :offset_account_number
  audited redacted: %i[offset_account_number], except: %i[approvers_notified_at updated_at]

  belongs_to :entity
  belongs_to :fund
  belongs_to :changed_by, class_name: "User", optional: true
  belongs_to :confirmed_by, class_name: "User", optional: true

  # Tenant and fund never change after creation (Security items 2, 3)
  attr_readonly :entity_id, :fund_id

  # E2 — spaces and dashes typed into a routing number are dropped before checking and saving
  normalizes :bank_routing_number, with: ->(value) { AbaRouting.normalize(value) }
  normalizes :offset_account_number, with: ->(value) { value.to_s.gsub(/[\s-]/, "").presence }
  normalizes :bank_name, :company_id, :company_name, :entry_description, with: ->(value) { value.to_s.strip.presence }

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validate :fund_in_same_firm
  # X1 — NACHA only for USD funds, also when the page is bypassed
  validate :nacha_needs_usd, if: :nacha?

  # E3, X3, E5 — the NACHA field widths, which are also the column widths: checked whatever the kind, so a value
  # never reaches MySQL too long for its column
  validates :bank_routing_number, length: { maximum: 9 }
  validates :bank_name, length: { maximum: 23 }
  validates :company_id, length: { maximum: 10 }
  validates :company_name, length: { maximum: 16 }
  validates :entry_description, length: { maximum: 10 }
  validates :routing_source, length: { maximum: 100 }

  with_options if: :nacha? do
    # X4 — every originator detail the NACHA headers need
    validates :bank_routing_number, :bank_name, :company_id, :company_name, :entry_description, :routing_source,
              presence: true
    validates :company_id, format: { with: /\A[A-Za-z0-9]{1,10}\z/, message: "must be 1–10 letters or digits" }, allow_blank: true
    validate :bank_routing_number_checksum
    validate :routing_source_allowed
    validate :account_type_map_values
    # X7 — a balancing debit needs the fund's own account
    validates :offset_account_number, presence: { message: "can't be blank" }, if: :offset_debit
    validates :offset_account_number, format: { with: /\A[A-Za-z0-9]{4,17}\z/, message: "must be 4–17 letters or digits" },
                                      allow_blank: true
  end

  # Bank template (X9–X16): the file, its header row, and what fills each column
  with_options if: :bank_template? do
    validate :template_file_allowed
    validate :header_row_in_range
    # (an inner if: replaces with_options' if:, so the kind is checked here again)
    validate :template_columns_match, if: -> { bank_template? && errors.none? }
    validate :column_mappings_allowed
  end

  scope :active, -> { where(status: "active") }

  # Error messages read "Routing number field …", "Fund account number …" (X5, X7) — the words on the page
  def self.human_attribute_name(attribute, options = {})
    SETTING_LABELS[attribute.to_s] || super
  end

  # Payout files are a US-deployment feature (user decision 2026-12-09): the US server (CURRENT_SITE=US) offers
  # them; on any other server the menu items are hidden and every payout file action is refused by the policies.
  def self.site_enabled?
    ENV.fetch("CURRENT_SITE", "").strip.casecmp?("US")
  end

  # D1 — the fund's format, or nil (Fund has no association: no change to an existing model)
  def self.for_fund(fund)
    find_by(fund_id: fund.id)
  end

  # The firm's KYC account types, as the KYC form lists them (firm setting, else the default list)
  def self.account_types_for(entity)
    configured = entity.entity_setting&.kyc_bank_account_types
    configured.present? ? configured.split(",").map(&:strip).compact_blank : InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES.map(&:strip)
  end

  # H3, E7, E8 — first-time pre-fill: "saving" → savings, "current"/"checking" → checking, anything else → none
  def self.default_account_type_map(entity)
    account_types_for(entity).index_with do |type|
      if type.match?(/saving/i)
        "savings"
      elsif type.match?(/current|checking/i)
        "checking"
      else
        "none"
      end
    end
  end

  # E10 — the routing sources offered: the KYC's IFSC/SWIFT box, then every KYC text field marked as a bank code
  # payout field. Returns { source => label }.
  def self.routing_source_options(entity, ifsc_label:)
    form_type_ids = FormType.where(entity_id: entity.id, name: FormCustomField::PAYOUT_FORM_TYPES).ids
    code_keys = FormCustomField.payout_keys_for(form_type_ids).select { |_name, key| key[:kind] == "code" }
    { IFSC_SOURCE => "#{ifsc_label} (KYC)" }.merge(code_keys.to_h { |name, key| ["#{FIELD_SOURCE_PREFIX}#{name}", key[:label]] })
  end

  # A new, unsaved format for a fund with its pre-filled values (H1, E4, H3)
  def self.build_for(fund)
    # E1 — NACHA is for USD funds only, so any other fund starts on the bank template
    new(fund:, entity_id: fund.entity_id, kind: fund.currency == "USD" ? "nacha" : "bank_template", status: "awaiting", header_row: 1, entry_description: "DISTRIB",
        company_name: fund.name.to_s.upcase.first(16), account_type_map: default_account_type_map(fund.entity))
  end

  def nacha?
    kind == "nacha"
  end

  def bank_template?
    kind == "bank_template"
  end

  def active?
    status == "active"
  end

  def awaiting?
    status == "awaiting"
  end

  # True when this save changes a setting a second approver must see (E9 — a save with no changes is not a change).
  # The same list the popup shows, so a format never goes back to awaiting for a change nobody is shown.
  def settings_changed?
    new_record? || changed.intersect?(shown_settings)
  end

  # The settings of the other kind, which a save of this kind ignores (they are hidden on the page)
  def self.other_kind_settings(kind)
    kind == "nacha" ? TEMPLATE_ONLY : NACHA_ONLY
  end

  # ① → ② Saves the form; a real change goes back to awaiting with this user as maker and alerts the other approvers
  # (H2, E17, E23). A save that changes nothing keeps the current status and sends nothing (E9).
  def save_change(by:)
    return save unless settings_changed?

    # D3 — the change waits for a second approver; any earlier confirmation no longer covers it
    assign_attributes(status: "awaiting", changed_by: by, changed_at: Time.current, confirmed_by: nil,
                      confirmed_at: nil, only_approver: false, approvers_notified_at: nil)
    unless save
      # The page re-renders with the errors: keep showing the stored state, not a change that was never saved
      restore_attributes(%w[status changed_by_id changed_at confirmed_by_id confirmed_at only_approver approvers_notified_at])
      return false
    end

    # H8 — tell the other approvers once the change is committed (the job claims approvers_notified_at, E22)
    format_id = id
    ActiveRecord.after_all_transactions_commit { PayoutNotifyJob.perform_later("format", format_id) }
    true
  end

  # ② H7, H9 — another approver (or the only approver, recorded as such) makes the awaiting change active.
  # X19 — nothing to confirm once active: returns false and writes no audit.
  # X38 — seen_version is the audit version the popup listed; a later save means the approver has not seen it all,
  # so nothing is confirmed (returns :changed).
  def confirm!(by:, only_approver: false, seen_version: nil)
    with_lock do
      return false unless awaiting?
      return :changed if seen_version && seen_version.to_i != current_version

      update!(status: "active", confirmed_by: by, confirmed_at: Time.current, only_approver: only_approver == true)
    end
    true
  end

  # ② E18 — what the confirm popup lists: each setting changed since the last confirmation, first old value → newest
  # value. Read from the audits, so several saves before a confirm (E23) show as one change per setting.
  def pending_changes
    changes = {}
    unconfirmed_audits.each do |audit|
      audit.audited_changes.slice(*shown_settings).each do |key, value|
        # The fund account is redacted in the audit (both sides read the same), so any audit of it is a change (H4)
        if key == "offset_account_number"
          changes[key] = { label: SETTING_LABELS[key], from: nil, to: :changed }
          next
        end

        from, to = audit.action == "create" ? [nil, value] : value
        changes[key] ||= { label: SETTING_LABELS[key], from: }
        changes[key][:to] = to
      end
    end
    # The fund account's audit is masked even when blank, so it only counts while there is an account (H4)
    changes.delete("offset_account_number") if offset_account_number.blank? && offset_account_number_in_database.blank?
    # A setting changed and changed back is not a change
    changes.values.reject { |change| change[:from] == change[:to] }
  end

  # NACHA: the firm account type → :checking / :savings, or nil when it is Not ACH or missing from the map (E36, E37)
  def account_type_code(type)
    return nil if type.blank?

    match = (account_type_map || {}).find { |key, _| key.to_s.strip.casecmp?(type.to_s.strip) }
    choice = match&.last
    %w[checking savings].include?(choice) ? choice.to_sym : nil
  end

  # D4 — the LP's routing number as the KYC holds it: the IFSC/SWIFT box, or a marked custom field.
  # field defaults to the NACHA routing source; a template column names its own (PayoutSources "routing").
  def routing_for(kyc, field = routing_source)
    return nil if kyc.nil? || field.blank?
    return kyc.ifsc_code if field == IFSC_SOURCE

    name = field.to_s.delete_prefix(FIELD_SOURCE_PREFIX)
    (kyc.json_fields || {})[name]
  end

  # Every routing field this format reads: NACHA's source, or each template column filled with a bank code
  def routing_fields
    return [routing_source].compact_blank if nacha?

    Array(column_mappings).filter_map { |mapping| mapping["format"].presence || IFSC_SOURCE if mapping["source"] == "routing" }.uniq
  end

  # "xlsx" or "csv", from the stored template's name
  def template_extension
    File.extname(template&.original_filename.to_s).delete(".").downcase.presence || "xlsx"
  end

  # The template's columns at its header row (for the mapping table), or nil when there is no readable template
  def template_columns
    return nil unless template

    template.open { |io| TemplateColumnReader.call(io:, ext: template_extension, header_row:)[:columns] }
  rescue TemplateColumnReader::Unreadable, Shrine::Error
    nil
  end

  # H10 — the columns filled with the same value for every LP
  def fixed_mappings
    Array(column_mappings).select { |mapping| mapping["source"] == "fixed" }
  end

  # The format's audit version, stamped on each batch so it is known which settings wrote a file
  def current_version
    audits.maximum(:version)
  end

  # The settings of this kind (a NACHA format's popup never lists the template's header row, and the reverse)
  def shown_settings
    nacha? ? SETTINGS - TEMPLATE_ONLY : SETTINGS - NACHA_ONLY
  end

  private

  # The audits after the last confirmation (or all, before the first)
  def unconfirmed_audits
    list = audits.order(:version).to_a
    last_confirm = list.rindex { |audit| Array(audit.audited_changes["status"]).last == "active" }
    last_confirm ? list[(last_confirm + 1)..] : list
  end

  # Security item 2 — the fund belongs to the format's firm
  def fund_in_same_firm
    errors.add(:fund_id, "must belong to the same firm") if fund && fund.entity_id != entity_id
  end

  # X9, X10, E16 — a template is needed, and only an .xlsx or .csv of up to 2 MB
  def template_file_allowed
    return errors.add(:base, TemplateColumnReader::WRONG_FILE) unless template

    TemplateColumnReader.check_file!(filename: template.original_filename, size: template.size)
  rescue TemplateColumnReader::Unreadable => e
    errors.add(:base, e.message)
  end

  # X16
  def header_row_in_range
    errors.add(:base, "Header row must be between 1 and #{TemplateColumnReader::MAX_ROWS}") unless header_row.to_i.between?(1, TemplateColumnReader::MAX_ROWS)
  end

  # X11 — the chosen row must hold the column names; and every filling must name a column of that row, at its place.
  # A template replaced (or a header row changed) under fillings made for the old one never saves (review finding).
  def template_columns_match
    columns = template.open { |io| TemplateColumnReader.call(io:, ext: template_extension, header_row:)[:columns] }
    names = columns.to_h { |column| [column[:index], column[:name]] }
    Array(column_mappings).each do |mapping|
      next unless mapping.is_a?(Hash) && names[mapping["index"]].to_s.first(100) != mapping["column"]

      errors.add(:base, "#{mapping['column'].to_s.first(100)}: not a column in row #{header_row} of this template — check the columns and save again")
    end
  rescue TemplateColumnReader::Unreadable => e
    errors.add(:base, e.message)
  end

  # X12–X15, Security item 4 — each filling from the catalogue only; an amount and an account number are required
  def column_mappings_allowed
    mappings = column_mappings
    return errors.add(:base, "Columns must be a list") unless mappings.nil? || mappings.is_a?(Array)

    mappings = Array(mappings)
    return errors.add(:base, "A template can have at most #{MAX_MAPPINGS} columns") if mappings.size > MAX_MAPPINGS

    routing_fields = self.class.routing_source_options(entity, ifsc_label: "").keys
    mappings.each do |mapping|
      column = mapping.is_a?(Hash) ? mapping["column"].to_s.first(100) : "A column"
      source = mapping.is_a?(Hash) ? mapping["source"].to_s : ""
      spec = PayoutSources::CATALOGUE[source]
      next errors.add(:base, "#{column}: unknown value to fill with") if spec.nil?

      format = mapping["format"].presence
      # A column no spreadsheet can have
      if !mapping["index"].is_a?(Integer) || !mapping["index"].between?(0, MAX_COLUMN_INDEX)
        errors.add(:base, "#{column}: unknown column")
      elsif source == "fixed" && mapping["value"].to_s.length > PayoutSources::FIXED_MAX
        errors.add(:base, "#{column}: fixed value is too long (maximum is #{PayoutSources::FIXED_MAX} characters)")
      elsif source == "routing" && format && routing_fields.exclude?(format)
        errors.add(:base, "#{column}: #{ROUTING_SOURCE_MESSAGE}")
      elsif spec[:formats] && format && !spec[:formats].key?(format)
        errors.add(:base, "#{column}: unknown format")
      end
    end
    sources = mappings.filter_map { |mapping| mapping["source"] if mapping.is_a?(Hash) }
    errors.add(:base, "Map at least one column to Net payable") unless sources.include?("net_payable")
    errors.add(:base, "Map at least one column to Account number") unless sources.include?("account_number")
  end

  # X1, E1
  def nacha_needs_usd
    errors.add(:base, USD_ONLY_MESSAGE) if fund && fund.currency != "USD"
  end

  # X2
  def bank_routing_number_checksum
    return if bank_routing_number.blank? || AbaRouting.valid?(bank_routing_number)

    errors.add(:base, "#{bank_routing_number} is not a valid ABA routing number")
  end

  # X5, X6, E6 — Security item 13: a stored source is checked when saved and only ever read as a json_fields key
  def routing_source_allowed
    return if routing_source.blank?
    return if routing_source == IFSC_SOURCE

    name = routing_source.delete_prefix(FIELD_SOURCE_PREFIX)
    form_type_ids = FormType.where(entity_id:, name: FormCustomField::PAYOUT_FORM_TYPES).ids
    code_keys = FormCustomField.payout_keys_for(form_type_ids).select { |_n, key| key[:kind] == "code" }
    return if routing_source.start_with?(FIELD_SOURCE_PREFIX) && code_keys.key?(name)

    errors.add(:routing_source, ROUTING_SOURCE_MESSAGE)
  end

  # X8 — only checking / savings / none
  def account_type_map_values
    bad = (account_type_map || {}).values.map(&:to_s).reject { |value| ACCOUNT_CHOICES.include?(value) }
    errors.add(:base, "Account type map: #{bad.first} is not Checking, Savings or Not ACH") if bad.any?
  end
end
