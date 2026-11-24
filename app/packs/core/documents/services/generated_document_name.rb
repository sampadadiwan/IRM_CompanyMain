# Resolves the name of a document generated from a template, using the template's own
# `document_name_pattern` custom field (Document form type, shown only when "Template" is on).
#
#   "{folio_id} - {investor} - {template} - {end_date:%d %b %Y}"
#
# Tokens are resolved from the record the document is generated for (the owner) and the
# values the generator passes in. A token is only valid where it applies -- {call_name} only
# on a capital remittance, {folio_id} only on a record that has a folio. Dates render as ISO
# (2026-09-30) unless the token carries a strftime format after a colon.
#
# The pattern deliberately offers nothing that changes between runs (no "generated at"):
# DocumentGeneratorBase#upload replaces the previous generated document *by name*, so a
# non-deterministic name would pile up a new copy on every regeneration.
#
# An invalid pattern (unknown token, token that does not apply here, format on a non-date
# token) never fails generation: #resolve returns nil, #error says why, and the caller falls
# back to the default name. One bad field must not stop a batch of 500 call notices.
class GeneratedDocumentName
  PATTERN_FIELD = "document_name_pattern".freeze
  TOKEN_REGEX = /\{\s*(\w+)\s*(?::([^}]*))?\}/
  DATE_TOKENS = %i[start_date end_date as_of].freeze
  DEFAULT_DATE_FORMAT = "%Y-%m-%d".freeze
  # Characters that are invalid in file names on Windows/macOS, and the name becomes the
  # attachment / download filename.
  UNSAFE_CHARS = %r{[/\\:*?"<>|]}
  MAX_LENGTH = 255

  # Shown on the document form (documents/_name_pattern_help) - keep in step with #token_values.
  TOKEN_HELP = [
    ["{template}", "This template's name", "All documents"],
    ["{fund}", "The fund's name", "Fund, commitment, call and distribution documents"],
    ["{investor}", "The investor's KYC name", "Commitment, KYC, call and distribution documents"],
    ["{folio_id}", "The folio", "Commitment, call and distribution documents"],
    ["{start_date}", "Statement start date", "Investor statements"],
    ["{end_date}", "Statement end date", "Investor statements"],
    ["{as_of}", "The document's as-of date", "Statements, call and distribution notices, fund documents"],
    ["{call_name}", "The capital call's name", "Call notices"],
    ["{distribution_name}", "The distribution's title", "Distribution notices"]
  ].freeze

  attr_reader :error

  # doc_template - the template Document (template: true) the file is generated from
  # model        - the record the generated document is attached to
  # tokens       - extra values from the generator, e.g. start_date:/end_date: (Date or String)
  def initialize(doc_template, model, tokens = {})
    @doc_template = doc_template
    @model = model
    @tokens = tokens.compact
  end

  FORM_TYPE_NAME = "Document".freeze

  # The firm's Document custom form, if it has one.
  def self.form_type_for(entity_id)
    FormType.where(entity_id:, name: FORM_TYPE_NAME).last
  end

  # One-click setup from the document form ("Set up document naming"): creates the firm's Document
  # custom form if it has none, and the document_name_pattern field on it, shown only on templates.
  # Idempotent - a second click (or a field an admin already added by hand) changes nothing.
  # Note: creating the form type runs FormType#update_models, which stamps form_type_id onto the
  # firm's existing documents - the same as creating it by hand on Custom Forms.
  def self.setup_pattern_field!(entity_id)
    FormType.transaction do
      form_type = form_type_for(entity_id) || FormType.create!(entity_id:, name: FORM_TYPE_NAME, tag: "Default")
      form_type.form_custom_fields.find_or_create_by!(name: PATTERN_FIELD) do |field|
        field.field_type = "TextField"
        field.label = "Document Name Pattern"
        field.help_text = "Names the documents generated from this template, e.g. {folio_id} - {investor} - {template}. " \
                          "Leave blank for the default name."
        field.condition_on = "template"
        field.condition_criteria = "eq"
        field.condition_params = "true"
        field.condition_state = "show"
      end
    end
  end

  def self.pattern_for(doc_template)
    (doc_template&.json_fields || {})[PATTERN_FIELD].to_s.strip.presence
  end

  def pattern
    self.class.pattern_for(@doc_template)
  end

  # The resolved name, or nil when the template has no pattern or the pattern is invalid.
  def resolve
    return nil if pattern.blank?

    values = token_values
    name = pattern.gsub(TOKEN_REGEX) do
      key = Regexp.last_match(1).to_sym
      format = Regexp.last_match(2)
      return invalid("Unknown or inapplicable token {#{key}}") unless values.key?(key)

      render_value(key, values[key], format) || (return nil)
    end

    name = sanitize(name)
    return invalid("Pattern resolved to an empty name") if name.blank?

    name
  end

  private

  def invalid(message)
    @error = "#{message} in document name pattern \"#{pattern}\" on template \"#{@doc_template.name}\""
    nil
  end

  def render_value(key, value, format)
    if DATE_TOKENS.include?(key)
      date = value.is_a?(String) ? Time.zone.parse(value)&.to_date : value
      return invalid("{#{key}} is not a date") if date.nil?

      # locale: :en keeps month names stable whatever locale the job happens to run under
      # (rails-i18n's :ja would otherwise give kanji months for %b).
      I18n.l(date.to_date, format: format.presence || DEFAULT_DATE_FORMAT, locale: :en)
    elsif format.present?
      invalid("{#{key}} does not take a format")
    else
      value.to_s
    end
  end

  def sanitize(name)
    name.gsub(UNSAFE_CHARS, " ").squish.truncate(MAX_LENGTH, omission: "")
  end

  # Only the tokens that apply to this owner are present as keys; a key with a nil value
  # (e.g. a commitment without a folio_id yet) renders as blank rather than being rejected.
  def token_values
    values = { template: @doc_template.name }
    values[:fund] = fund_name if fund_name_applies?
    values[:investor] = investor_name if investor_applies?
    values[:folio_id] = @model.folio_id if @model.respond_to?(:folio_id)
    values[:call_name] = @model.capital_call&.name if @model.is_a?(CapitalRemittance)
    values[:distribution_name] = @model.capital_distribution&.title if @model.is_a?(CapitalDistributionPayment)
    values.merge(@tokens.slice(*DATE_TOKENS))
  end

  def fund_name_applies?
    @model.is_a?(Fund) || @model.respond_to?(:fund)
  end

  def fund_name
    @model.is_a?(Fund) ? @model.name : @model.fund&.name
  end

  def investor_applies?
    @model.is_a?(InvestorKyc) || @model.respond_to?(:investor_kyc) || @model.respond_to?(:investor_name)
  end

  def investor_name
    return @model.full_name.presence || @model.investor_name if @model.is_a?(InvestorKyc)

    kyc = @model.investor_kyc if @model.respond_to?(:investor_kyc)
    kyc&.full_name.presence || (@model.investor_name if @model.respond_to?(:investor_name))
  end
end
