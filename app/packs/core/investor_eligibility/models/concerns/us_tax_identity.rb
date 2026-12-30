# The US side of a KYC's identity (us-spv-investor-onboarding, design D6 and card ①):
#   tax_id                       — SSN / EIN / ITIN / foreign tax ID. On the US site only, another name for the PAN column
#   country_code, us_state_code  — where the investing entity resides (ResidencyCodes)
#
# TODO: US tax IDs are stored in PAN as plain text, as they always were. An encrypted column of their own was built and
# taken out before release (decided 29 Dec 2026: alias for now, revisit later). To bring it back: a new column (PAN holds
# only 15 characters, too short for encrypted text), and move the numbers out of PAN and out of its audit history.
# Commit eaf66e6af7 has the working version, with the move task.
#
# Off the US site there is no tax_id at all: KYC forms, grids, JSON, exports and AI tools never learn of it (E25). Every
# branch about the KYC's PAN or tax ID asks InvestorKyc.us_tax_id?, never the site itself. Declarations and tax forms do
# not: they follow the firm's SPV switch on every site (SpvEligibility.enabled_for?), and a W-9's number is in PAN.
module UsTaxIdentity
  extend ActiveSupport::Concern

  TAX_ID_MAX_LENGTH = 15
  MASK = "•••••".freeze
  TAX_ID_FIELDS = %w[PAN tax_id].freeze
  RESIDENCY_COLUMNS = %w[country_code us_state_code].freeze

  included do
    alias_attribute :tax_id, :PAN if ENV.fetch("CURRENT_SITE", "").strip.casecmp?("US")

    # Evidence a filing or an investor's eligibility rests on: a KYC that has any can't be deleted
    # (before_destroy below, on every site, even after the SPV switch is turned off)
    has_many :investor_eligibility_declarations, dependent: nil
    has_many :investor_tax_forms, dependent: nil
    has_many :spv_acknowledgements, dependent: nil
    before_destroy :keep_eligibility_evidence, prepend: true, if: -> { InvestorEligibilityDeclaration.table_exists? }

    validate :us_identity_valid, if: -> { self.class.us_tax_id? }
    # On every site: an India-site member of a US SPV fills in the residence too (E26)
    validate :residency_valid, if: :residency_changed?
    # Fund users' saves and imports skip validations (save(validate: false)), but a code that is not on the list is
    # wrong, not half-filled: refused on every save, as the ABA routing number is (X1)
    before_save :refuse_invalid_residency, prepend: true, if: -> { self.class.us_tax_id? || residency_changed? }
  end

  class_methods do
    # True where a KYC has a US tax ID instead of a PAN. Read from the class, so it can never say yes where the KYC has
    # no tax_id
    def us_tax_id?
      attribute_aliases.key?("tax_id")
    end

    # What to look a KYC up by. On the US site every written form of the number, as it is stored the way it was typed:
    # 123-45-6789 also finds 123456789 (E24). The PAN as given elsewhere
    def tax_identifier_forms(value)
      us_tax_id? && value.present? ? IntegrationMatcher.tax_id_forms(value) : value
    end

    # The column that holds a KYC's tax identifier on this site
    def tax_identifier_column
      us_tax_id? ? :tax_id : :PAN
    end

    # Its heading in Excel files
    def tax_identifier_header
      us_tax_id? ? human_attribute_name(:tax_id) : "PAN"
    end

    # Document extraction rules without those that would read a US tax ID; every rule elsewhere
    def without_tax_id_rules(rules)
      return rules unless us_tax_id?

      rules.reject { |rule| TAX_ID_FIELDS.include?(rule["target_field"].to_s.strip) }
    end
  end

  # Whether this KYC's screens ask for country and state: always on the US site; elsewhere only for a member of a US SPV,
  # whose state notices are worked out from them (E26). The cheap tests come first, so other firms' pages gain no query
  def residency_fields?
    return true if self.class.us_tax_id?
    return false unless persisted? && has_attribute?("country_code") && entity.permissions.enable_spv?

    CapitalCommitment.exists?(investor_id:, fund_id: SpvFilingAccess.us_spvs.where(entity_id:).select(:id))
  end

  # The PAN (India) or the US tax ID, in full: for the KYC's own form, page and exports only
  def tax_identifier
    public_send(self.class.tax_identifier_column)
  end

  # The tax identifier without the spaces and dashes it may have been typed with
  def plain_tax_id
    tax_identifier.to_s.gsub(/[\s-]/, "")
  end

  # Nine digits are an SSN, EIN or ITIN, never a PAN: not to be sent to the Indian PAN check on any site
  def us_tax_number?
    plain_tax_id.match?(/\A\d{9}\z/)
  end

  # E7 — the last four characters, e.g. "•••••6789"; nil when there is none
  def masked_tax_id
    value = plain_tax_id
    return nil if value.blank?

    # A number of four characters or fewer would be shown whole
    value.length > 4 ? "#{MASK}#{value.last(4)}" : MASK
  end

  # E23, E25 — a KYC's JSON never carries the full US tax ID by default; the residency columns appear only where the
  # screens have them
  def serializable_hash(options = nil)
    hidden = self.class.us_tax_id? ? ["PAN"] : RESIDENCY_COLUMNS
    options = (options || {}).dup
    options[:except] = Array(options[:except]).map(&:to_s) | hidden
    super
  end

  private

  def us_identity_valid
    require_tax_id_for_pan
    errors.add(:tax_id, :too_long, count: TAX_ID_MAX_LENGTH) if will_save_change_to_tax_id? && tax_id.to_s.length > TAX_ID_MAX_LENGTH
  end

  def residency_valid
    residency_errors.each { |attribute, message| errors.add(attribute, message) }
  end

  # Asked on every save of every site, so it tolerates a table without the columns and rows loaded without them
  def residency_changed?
    has_attribute?("country_code") && has_attribute?("us_state_code") &&
      (will_save_change_to_country_code? || will_save_change_to_us_state_code?)
  end

  # The KYC's PAN presence rule was written for India: on the US site it is the tax ID that must be filled in
  def require_tax_id_for_pan
    errors.delete(:PAN)
    errors.add(:tax_id, :blank) if tax_id.blank?
  end

  # Only what this save changes: an old KYC with no residency stays savable
  def residency_errors
    return {} unless residency_changed?

    found = {}
    found[:country_code] = "is not a country on the list" if country_code.present? && !ResidencyCodes::COUNTRIES.key?(country_code)
    if country_code == ResidencyCodes::UNITED_STATES
      found[:us_state_code] = "is needed for the United States" if us_state_code.blank?
      found[:us_state_code] = "is not a US state on the list" if us_state_code.present? && !ResidencyCodes::US_STATES.key?(us_state_code)
    end
    found
  end

  def keep_eligibility_evidence
    return if investor_eligibility_declarations.none? && investor_tax_forms.none? && spv_acknowledgements.none?

    errors.add(:base, "Cannot delete a KYC that has eligibility declarations, tax forms or ticked statements")
    throw(:abort)
  end

  def refuse_invalid_residency
    # An empty select posts ""; and only a US residence has a state (E1)
    self.country_code = country_code.presence
    self.us_state_code = nil unless country_code == ResidencyCodes::UNITED_STATES && us_state_code.present?

    found = residency_errors
    return if found.empty?

    found.each { |attribute, message| errors.add(attribute, message) }
    throw(:abort)
  end
end
