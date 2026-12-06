# Stores all settings not used by the UI / used typically by background jobs to handle entity related features
# This enables us to make the Entity small as its used in every request,
# while moving other attributes to EntitySetting
class EntitySetting < ApplicationRecord
  # KpiDateUtils memoizes the fiscal-year offset for a request / job
  after_save { UnitOfWorkCache.clear(:fy_month_offset) }
  after_rollback { UnitOfWorkCache.clear(:fy_month_offset) }

  # M3 (OWASP 2026-11): each firm's own third-party credentials, encrypted at rest with the app's Active Record
  # encryption keys (existing rows converted by migration 20261109130000). Read and written as plain strings through
  # the model, so every caller (WhatsApp, Digio, the LLM clients) is unchanged.
  encrypts :whatsapp_token, :digio_client_secret, :openai_api_key, :anthropic_api_key, :gemini_api_key, :openrouter_api_key
  # A blank key is stored as NULL, not encrypted: Rails encrypts "" into a non-empty value, which SupportAgent's
  # "key present" SQL (IS NOT NULL AND != '') would read as a key. Blank and NULL already meant "no key".
  normalizes :whatsapp_token, :digio_client_secret, :openai_api_key, :anthropic_api_key, :gemini_api_key,
             :openrouter_api_key, with: ->(value) { value.presence }

  include Trackable.new(associated_with: :entity)

  belongs_to :entity
  extend Enumerize

  enumerize :db_dumps_frequency, in: %i[daily weekly monthly interval custom_days adhoc], default: :daily

  # The KRA agency Digio fetches this entity's KRA records through, sent as service_provider on every lookup.
  # Digio's KRA spec accepts exactly these values.
  KRA_SERVICE_PROVIDERS = %w[NDML CDSL CAMS].freeze
  normalizes :kra_service_provider, with: ->(value) { value.to_s.strip.upcase.presence }
  validates :kra_service_provider, inclusion: { in: KRA_SERVICE_PROVIDERS, message: "must be NDML, CDSL or CAMS" }, allow_blank: true

  validates :from_email, length: { maximum: 100 }
  validates :mailbox, length: { maximum: 30 }
  validates :investor_presentations_email, length: { maximum: 100 }, allow_blank: true
  validates :kpi_reminder_frequency, length: { maximum: 10 }, allow_blank: true
  validates :regulatory_env, length: { maximum: 20 }, allow_blank: true
  validates :db_dumps_retention_period, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :db_dumps_interval, numericality: { only_integer: true, greater_than: 0 }, if: -> { db_dumps_frequency&.interval? }
  validates :db_dumps_custom_days, presence: true, if: -> { db_dumps_frequency&.custom_days? }
  serialize :kpi_doc_list, type: Array

  before_save :check_esign_provider
  before_create :set_kanban_steps

  before_save :validate_document_colors
  # Evergreen wording overrides (EvergreenLabels): only a known unit word, and a fresh cache when they change
  validate :evergreen_unit_label_allowed
  # C2 — the expense filter is evaluated on a PortfolioInvestment (PortfolioInvestment#expense_cents):
  # checked on save against the expense_filter profile in log (warning) / enforce (error) mode only,
  # with the locals that method's binding carries
  validate :expense_filter_sandboxed, if: -> { portflio_expense_account_entry_filter.present? && will_save_change_to_portflio_expense_account_entry_filter? }
  def expense_filter_sandboxed
    FormulaSandbox.validate_attribute(self, :portflio_expense_account_entry_filter, profile: "expense_filter", locals: %i[expense_fields total])
    # SB1 — a new or edited filter must pass the allowlist in every mode; an edit is refused only for what it adds
    # (none is stored in production as of 2026-12-06)
    FormulaSandbox.validate_new_or_edited(
      self, :portflio_expense_account_entry_filter, profile: "expense_filter", locals: %i[expense_fields total],
                                                    stored_violations: lambda {
                                                      stored = portflio_expense_account_entry_filter_in_database
                                                      next [] if new_record? || stored.blank?

                                                      FormulaSandbox.safe_violations(stored, profile: "expense_filter", locals: %i[expense_fields total])
                                                    }
    )
  end
  before_validation :compact_evergreen_labels
  after_commit :clear_evergreen_labels_cache, if: -> { saved_change_to_evergreen_labels? }
  # M13 (OWASP 2026-11) K3 / D13 — switching maker–checker OFF is announced to the firm's other company admins and
  # approvers, so the control can't be removed quietly. Switching it on, or saving it unchanged, sends nothing (E54,
  # E55). The change itself is in the entity's audit trail (Trackable above).
  after_update_commit :announce_maker_checker_off, if: -> { saved_change_to_approval_maker_checker == [true, false] }
  # Add new flags to the end of this list
  flag :custom_flags, %i[no_password_login]

  # Keep only the words actually changed (a blank field means "use the default"); nil when none
  def compact_evergreen_labels
    return if evergreen_labels.nil?

    self.evergreen_labels = evergreen_labels.to_h.transform_values { |v| v.to_s.strip }.compact_blank.presence
  end

  def evergreen_unit_label_allowed
    unit = evergreen_labels.to_h["unit"].presence
    errors.add(:evergreen_labels, "unit must be one of #{EvergreenLabels::UNIT_TERMS.join(', ')}") if unit && EvergreenLabels::UNIT_TERMS.exclude?(unit)
  end

  # H25 — after the save commits, with the person who switched it off (Current.user: the real person, support
  # included); MakerCheckerNotices picks the recipients and sends email + bell
  def announce_maker_checker_off
    MakerCheckerNotices.switched_off(self, Current.user)
  end

  def clear_evergreen_labels_cache
    Rails.cache.delete(EvergreenLabels.cache_key(entity_id))
  end

  def validate_document_colors
    if document_colors.blank?
      self.document_colors = {}
      return
    end
    if document_colors.is_a?(String)
      begin
        self.document_colors = JSON.parse(document_colors)
      rescue JSON::ParserError
        errors.add(:document_colors, "must be a valid JSON string")
        throw(:abort)
      end
    end
  end

  def get_document_colors
    if document_colors.is_a?(String)
      begin
        JSON.parse(document_colors)
      rescue JSON::ParserError
        {}
      end
    elsif document_colors.is_a?(Hash)
      document_colors
    else
      {}
    end
  end

  # Features an eSign provider offers beyond send / track / cancel. Policies and views ask
  # esign_supports?(feature) instead of comparing provider names (E2, E26).
  ESIGN_CAPABILITIES = { "Zoho" => %i[expiry_settings reminders extend_expiry connection] }.freeze

  def esign_supports?(feature)
    ESIGN_CAPABILITIES.fetch(esign_provider.to_s, []).include?(feature)
  end

  def check_esign_provider
    self.esign_provider = "Digio" if esign_provider.blank?
    self.esign_provider = esign_provider.strip.capitalize
  end

  def start_of_financial_year_date(date = nil, nil_if_not_set: false)
    return nil if date.nil? && nil_if_not_set

    date ||= Time.zone.today
    offset = month_offset_for_fy.present? ? month_offset_for_fy.to_i : self.class.geo_default_month_offset_for_fy
    self.class.compute_start_of_financial_year_date(date, offset)
  end

  # 0-based fiscal-year-start-month fallback used whenever an entity/portco has not set
  # month_offset_for_fy explicitly. Keyed off CURRENT_SITE, the per-country deployment marker
  # already used for SMS/user-sync (see SmsDeliverable) — US server defaults to January; IN and
  # any other/blank value keep the pre-existing April default.
  def self.geo_default_month_offset_for_fy
    case ENV.fetch("CURRENT_SITE", "").strip.upcase
    when "US" then 0
    else 3
    end
  end

  # Shared arithmetic behind start_of_financial_year_date, factored out so WithCustomField and
  # ApplicationRecordSqlite (which resolve month_offset_for_fy from json_fields rather than this
  # class's DB column) don't each reimplement it. Pure function: no DB access, no ActiveRecord.
  def self.compute_start_of_financial_year_date(end_date, month_offset_for_fy)
    fy_start_date = end_date.month > month_offset_for_fy ? end_date.beginning_of_year : (end_date.beginning_of_year - 1.year)
    fy_start_date + month_offset_for_fy.months
  end

  def to_s
    "#{entity.name} settings"
  end

  # Returns grouped options for select, filtered to providers with a configured API key.
  # Format matches grouped_options_for_select: [["Provider", [["Label", "model-id"], ...]], ...]
  def available_llm_models
    LlmModels::PROVIDERS.filter_map do |_key, provider|
      next if send(provider[:key_field]).blank?

      [provider[:label], provider[:models]]
    end
  end

  def fetch_whatsapp_endpoint
    whatsapp_endpoint.present? && whatsapp_token.present? ? whatsapp_endpoint : Rails.application.credentials[:WHATSAPP_API_ENDPOINT]
  end

  def fetch_whatsapp_token
    whatsapp_token.present? && whatsapp_endpoint.present? ? whatsapp_token : Rails.application.credentials[:WHATSAPP_ACCESS_TOKEN]
  end

  def fetch_whatsapp_template(template_name)
    whatsapp_templates.present? && whatsapp_token.present? && whatsapp_endpoint.present? ? JSON.parse(whatsapp_templates)[template_name.to_s] : ENV.fetch('CAPHIVE_NOTIFICATION')
  end

  def digio_auth_token
    Base64.strict_encode64("#{digio_client_id}:#{digio_client_secret}") if digio_client_id.present? && digio_client_secret.present?
  end

  # Run after restoring a production dump for development (docs/operations/prod_restore.md, step 4): sandbox mode,
  # 2FA and WhatsApp off, root passwords reset, and — P1, OWASP review 2026-11 — every investor's personal data
  # (PAN, bank account, date of birth, KYC provider responses, identity custom fields, and the same values in
  # history) replaced by DevPiiScrubber, so no restored copy keeps real values on a developer's machine.
  #
  # Runs under Chewy.strategy(:bypass): saving the root users below fires Chewy's search-index callbacks, and Chewy
  # refuses with Chewy::UndefinedUpdateStrategy unless a strategy is declared. The Rails console declares one, a
  # `rails runner` script doesn't (that is how the 2026-11-09 run on the 33066 copy failed). :bypass skips
  # re-indexing, which is right for a restored copy: its Elasticsearch isn't production's and may not be running.
  # The PII scrub is unaffected either way (raw SQL, no callbacks).
  def self.disable_all(reset: false)
    return unless development_copy?

    Chewy.strategy(:bypass) do
      EntitySetting.update_all(sandbox: true)
      # update_all skips TwoFactorAuthenticatable#clear_two_factor_method_when_disabled, so
      # forget the method explicitly or a dev user re-enabling 2FA lands on a code screen
      # with no secret.
      User.update_all(whatsapp_enabled: false, two_factor_enabled: false,
                      two_factor_mode: nil, otp_secret: nil, consumed_timestep: nil)

      root_emails = ["admin@altx.com", "admin@caphive.us"]

      root_emails.each do |email|
        root = User.find_by email: email
        if root.present?
          root.password = "password"
          root.save
        end
      end

      if reset
        User.find_each do |u|
          u.password = "password"
          u.save
        end
      end

      # P1 — scrub investors' personal data in this restored copy (guards itself: local development DB only)
      DevPiiScrubber.new.call
    end
  end

  # Whether this process runs against a development copy (disable_all acts only then). Its own method so tests can
  # say "this is a development copy" without stubbing Rails.env for the whole scenario.
  def self.development_copy?
    Rails.env.development?
  end

  # --- MCP (AI Client Integration) Settings ---

  # @return [Boolean] whether MCP is enabled for this entity
  def mcp_enabled?
    mcp_enabled == true
  end

  # @return [Array<String>] roles allowed to use MCP
  def mcp_allowed_roles_list
    JSON.parse(mcp_allowed_roles || '["employee"]')
  rescue JSON::ParserError
    ["employee"]
  end

  # @param roles [Array<String>] roles to allow
  def mcp_allowed_roles_list=(roles)
    self.mcp_allowed_roles = Array(roles).compact_blank.to_json
  end

  # @return [Array<String>] allowed OAuth client names (empty = all)
  def mcp_allowed_clients_list
    JSON.parse(mcp_allowed_clients || '[]')
  rescue JSON::ParserError
    []
  end

  # @param clients [Array<String>] client names to allow
  def mcp_allowed_clients_list=(clients)
    self.mcp_allowed_clients = Array(clients).compact_blank.to_json
  end

  # --- CS Agent Judge Settings ---

  # @return [Boolean] whether LLM-as-judge is enabled for CS agent responses
  def cs_judge_enabled?
    cs_judge_enabled == true
  end

  # Resolves the LLM model for CS agent response judging.
  # Fallback: cs_judge_model → CS_JUDGE_MODEL env → entity default → DEFAULT_MODEL env → gpt-4o-mini
  #
  # @return [String] the resolved model name
  def cs_judge_model_name
    cs_judge_model.presence ||
      ENV.fetch("CS_JUDGE_MODEL", nil) ||
      default_llm_model.presence ||
      ENV.fetch("DEFAULT_MODEL", "gpt-4o-mini")
  end

  # rubocop : enable Rails/SkipsModelValidations

  private

  def set_kanban_steps
    self.kanban_steps = {
      "Deal" =>
      ["Pre Term Sheet Memo",
       "Information Memorandum",
       "Business Plan",
       "IC Minutes",
       "Final Term Sheet",
       "Diligence Reports",
       "Closing Investment Memo",
       "Transaction Documents",
       "CP Confirmation Certificate"],
      "KanbanBoard" => ["Todo", "In Progres", "Done", "Validated"]
    }
  end
end
