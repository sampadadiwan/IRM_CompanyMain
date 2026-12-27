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
  # F3 (support-assistant security fixes, X66) — the dev-restore reset (root users, password reset) lives in its own
  # file so the Support Assistant's code copy can leave it out; EntitySetting.disable_all is unchanged.
  extend EntitySettingDevPasswordReset

  enumerize :db_dumps_frequency, in: %i[daily weekly monthly interval custom_days adhoc], default: :daily

  validates :from_email, length: { maximum: 100 }
  validates :mailbox, length: { maximum: 30 }
  # The firm's filing address: the name before the @ (smart-email-filing). Checked only when it changes, so a
  # firm with an older value can still save its other settings.
  normalizes :mailbox, with: ->(value) { value.to_s.strip.downcase.presence }
  # E35 — the form posts an older "Incoming@Acme.com" back, and lower-casing it is not a change
  validate if: -> { mailbox.present? && mailbox != mailbox_in_database.to_s.strip.downcase } do
    problem = FirmFilingName.problem(mailbox, entity_id:)
    errors.add(:mailbox, problem) if problem
  end

  # The whole address, from what is saved: an older value may already be one
  def filing_address
    saved = mailbox_in_database
    return saved if saved.blank? || saved.include?("@")

    "#{saved}@#{EmailFiling.domain}"
  end
  validates :investor_presentations_email, length: { maximum: 100 }, allow_blank: true
  validates :kpi_days_to_report, numericality: { only_integer: true, in: 1..365 }, allow_nil: true
  validates :kpi_reminder_frequency, length: { maximum: 10 }, allow_blank: true
  validates :regulatory_env, length: { maximum: 20 }, allow_blank: true
  validates :db_dumps_retention_period, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :db_dumps_interval, numericality: { only_integer: true, greater_than: 0 }, if: -> { db_dumps_frequency&.interval? }
  validates :db_dumps_custom_days, presence: true, if: -> { db_dumps_frequency&.custom_days? }
  serialize :kpi_doc_list, type: Array
  # Jarvis allowances (design D9, X19): each value inside JarvisLimits::CEILINGS; blank = the default. Only CapHive
  # super admins can set them (Admin::EntitiesController#update); every change is audited by Trackable.
  validate :jarvis_allowances_within_ceilings
  # Agent outbox allowances (add-jarvis-outbox D37): blank = 200 a day; 1..1000 otherwise. Super admins only (Admin::EntitiesController).
  validates :outbox_drafts_per_day, :outbox_sends_per_day, numericality: { only_integer: true, in: 1..1000 }, allow_nil: true
  # Jarvis slow brain (add-jarvis-slow-brain D35, D36, D47): deep-answer allowances inside their ceilings (blank = default), the front door,
  # and a pinned deep model the firm has a key for. Super admins only (Admin::EntitiesController, phase 6).
  JARVIS_FRONT_DOORS = %w[support_assistant both jarvis].freeze
  validates :jarvis_front_door, inclusion: { in: JARVIS_FRONT_DOORS }
  validate :jarvis_deep_allowances_within_ceilings
  validate :jarvis_slow_brain_settings_consistent
  # The admin select's "Automatic" posts a blank: stored as nil (no pin)
  before_validation { self.jarvis_slow_brain_model = nil if jarvis_slow_brain_model.blank? }

  # add-jarvis-wow D70, E424: allowing or stopping stage mode is a security event, whoever saves it (the admin form is super-admin only)
  after_commit :record_jarvis_stage_allowed, on: :update
  # Letting Jarvis make changes, or stopping it (JarvisChanges), is a security event too
  after_commit :record_jarvis_changes_allowed, on: :update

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

  def record_jarvis_stage_allowed
    change = saved_change_to_jarvis_stage_allowed
    return unless change

    SecurityEvents.record("jarvis_stage_allowed", entity_id: entity_id, details: { entity: entity&.name, allowed: change.last })
  end

  def record_jarvis_changes_allowed
    change = saved_change_to_jarvis_changes_allowed
    return unless change

    SecurityEvents.record("jarvis_changes_allowed", entity_id: entity_id, details: { entity: entity&.name, allowed: change.last })
  end

  # X19 — the messages are exact: "Jarvis lookups per minute must be at most 120", "Jarvis retention must be between 30
  # and 3650 days", "Jarvis sessions per day must be at least 1"
  def jarvis_allowances_within_ceilings
    JarvisLimits::CEILINGS.each do |key, range|
      value = public_send(:"jarvis_#{key}")
      next if value.nil? || range.cover?(value)

      label = key == :retention_days ? "Jarvis retention" : "Jarvis #{key.to_s.tr('_', ' ')}"
      errors.add(:base, "#{label} #{jarvis_range_words(range, key)}")
    end
  end

  # "Jarvis deep answers a day must be between 1 and 200"
  def jarvis_deep_allowances_within_ceilings
    JarvisDeepLimits::CEILINGS.each do |column, range|
      value = public_send(column)
      next if value.nil? || range.cover?(value)

      errors.add(:base, "#{JarvisDeepLimits::LABELS.fetch(column)} must be between #{range.begin} and #{range.end}")
    end
  end

  # A pinned model must be one the firm has a key for; the Jarvis front door needs Jarvis switched on for the firm first
  def jarvis_slow_brain_settings_consistent
    errors.add(:base, "The firm has no key for that model.") if jarvis_slow_brain_model.present? && available_llm_models.none? { |_label, models| models.any? { |(_name, id)| id == jarvis_slow_brain_model } }
    return unless jarvis_front_door != "support_assistant" && !entity&.permissions&.enable_jarvis?

    errors.add(:base, "Jarvis must be switched on for this firm first.")
  end

  # Open range: "at least 1". Closed range: "between 1 and 120" (days for retention), so 0 and 500 both read true.
  def jarvis_range_words(range, key)
    return "must be at least #{range.begin}" if range.end.nil?

    "must be between #{range.begin} and #{range.end}#{' days' if key == :retention_days}"
  end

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
