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

  # Shown on the document form (documents/_name_pattern_help) - keep in step with #token_values
  # and KINDS below. "Works on" is the full answer, for a template whose type the form cannot tell.
  TOKEN_HELP = [
    ["{template}", "This template's name", "All documents"],
    ["{fund}", "The fund's name", "Commitment agreements, commitment-level statements, call and distribution notices, fund documents"],
    ["{investor}", "The investor's KYC name", "Commitment agreements, statements, KYC documents, call and distribution notices, EOIs"],
    ["{folio_id}", "The folio", "Commitment agreements, commitment-level statements, call and distribution notices"],
    ["{start_date}", "The period's start date", "Statements, fund documents and portfolio reports generated for a period"],
    ["{end_date}", "The period's end date", "Statements, fund documents and portfolio reports generated for a period"],
    ["{as_of}", "The document's as-of date", "Statements, call and distribution notices, fund documents and portfolio reports " \
                                             "generated for a period"],
    ["{call_name}", "The capital call's name", "Call notices"],
    ["{distribution_name}", "The distribution's title", "Distribution notices"],
    ["{company}", "The portfolio company's name", "Portfolio reports"]
  ].freeze

  # What a template's tag says it generates, and so exactly which tokens its documents get
  # (#token_values for that owner + what its generator passes). Templates chosen by id - KYC
  # documents, portfolio reports - have no telling tag and get the full TOKEN_HELP table.
  # pattern: false - the generator keeps its own name and ignores the pattern (DocumentGeneratorBase#upload
  # name_pattern: false): evergreen notes carry the fill id so two orders on one folio don't replace each
  # other's document; secondaries documents have nothing to name them by but {template}.
  KINDS = {
    commitment: { label: "commitment agreements", tokens: %w[template fund investor folio_id] },
    statement: { label: "investor statements", tokens: %w[template fund investor folio_id start_date end_date as_of], period: true,
                 note: "{fund} and {folio_id} work only on commitment-level statements, not KYC-level ones." },
    call: { label: "call notices", tokens: %w[template fund investor folio_id call_name as_of] },
    distribution: { label: "distribution notices", tokens: %w[template fund investor folio_id distribution_name as_of] },
    fund: { label: "fund documents", tokens: %w[template fund start_date end_date as_of], period: true,
            note: "The dates work only when the document is generated for a period." },
    eoi: { label: "expressions of interest", tokens: %w[template investor] },
    evergreen: { label: "evergreen contract notes and redemption advices", pattern: false },
    secondaries: { label: "secondary sale documents", pattern: false }
  }.freeze

  KIND_BY_TAG = {
    "Commitment Template" => :commitment, "Investor Statement Template" => :statement, "SOA Template" => :statement,
    "Call Template" => :call, "Distribution Template" => :distribution, "Fund Template" => :fund,
    "Contract Note Template" => :evergreen, "Redemption Advice Template" => :evergreen,
    "Offer Template" => :secondaries, "Buyer Template" => :secondaries, "Allocation Template" => :secondaries
  }.freeze

  # The KINDS key for a template, or nil when its tag / owner does not say (the form then shows every token).
  def self.kind_for(template)
    return :secondaries if template.owner_type == "SecondarySale"
    return :eoi if template.owner_type == "InvestmentOpportunity"

    KIND_BY_TAG[template.owner_tag.to_s.strip] || (:statement if template.owner_tag.present? && template.is_soa_template?)
  end

  # TOKEN_HELP rows for a template: only its kind's tokens when the kind is known, otherwise all of them.
  def self.token_help_for(kind)
    tokens = kind && KINDS.dig(kind, :tokens)
    return TOKEN_HELP unless tokens

    TOKEN_HELP.select { |token, _value, _applies| tokens.include?(token.delete("{}")) }
  end

  ALL_TOKENS = TOKEN_HELP.map { |token, _value, _applies| token.delete("{}") }.freeze
  PERIOD_TOKENS = %w[start_date end_date as_of].freeze

  # What is wrong with a pattern for a template of this kind, checked when the template is saved
  # (Document#document_name_pattern_valid) so a mistake shows on the form, not at generation time:
  # unknown tokens, tokens that don't apply to the kind, a format on a non-date token, and - for kinds
  # generated per period - no date at all, which would make every period's document replace the last.
  # Kinds that ignore the pattern (pattern: false) are not checked. [] when the pattern is fine.
  def self.pattern_errors(pattern, kind)
    return [] if pattern.blank?

    info = kind && KINDS[kind]
    return [] if info && info[:pattern] == false

    allowed = info ? info[:tokens] : ALL_TOKENS
    used = pattern.scan(TOKEN_REGEX)
    errors = used.filter_map do |token, format|
      if ALL_TOKENS.exclude?(token)
        "{#{token}} is not a token"
      elsif allowed.exclude?(token)
        "{#{token}} does not work on #{info[:label]}"
      elsif format.present? && DATE_TOKENS.exclude?(token.to_sym)
        "{#{token}} does not take a format"
      end
    end
    if info && info[:period] && used.none? { |token, _format| PERIOD_TOKENS.include?(token) }
      errors << "#{info[:label].capitalize} are generated per period - include {start_date}, {end_date} or {as_of}, " \
                "or each period's document replaces the last"
    end
    errors.uniq
  end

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

    name = sanitize("#{name}#{period_suffix}")
    return invalid("Pattern resolved to an empty name") if name.blank?

    name
  end

  private

  # Backstop for a document generated for a period whose pattern names no date (a template picked by id -
  # KYC documents, portfolio reports - is not checked for this when saved): append the period, or every
  # period's document would get the same name and replace the last.
  def period_suffix
    return "" if pattern.scan(TOKEN_REGEX).any? { |token, _format| PERIOD_TOKENS.include?(token) }

    dates = @tokens.values_at(:start_date, :end_date).filter_map do |value|
      date = value.is_a?(String) ? Time.zone.parse(value)&.to_date : value&.to_date
      date&.strftime(DEFAULT_DATE_FORMAT) # machine format, as an unformatted date token renders
    end
    dates.empty? ? "" : " #{dates.join(' to ')}"
  end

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
    values[:company] = @model.investor_name if @model.is_a?(Investor) # a portfolio report's portfolio company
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

  # Not on an Investor itself: the only documents generated for one are portfolio reports, where it is the
  # portfolio company - that is {company}, and an {investor} there would name the company misleadingly.
  def investor_applies?
    return false if @model.is_a?(Investor)

    @model.is_a?(InvestorKyc) || @model.respond_to?(:investor_kyc) || @model.respond_to?(:investor_name)
  end

  def investor_name
    return @model.full_name.presence || @model.investor_name if @model.is_a?(InvestorKyc)

    kyc = @model.investor_kyc if @model.respond_to?(:investor_kyc)
    kyc&.full_name.presence || (@model.investor_name if @model.respond_to?(:investor_name))
  end
end
