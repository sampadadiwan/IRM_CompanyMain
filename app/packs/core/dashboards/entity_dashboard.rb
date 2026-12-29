require "administrate/base_dashboard"

class EntityDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = {
    parent_entity: Field::BelongsTo.with_options(class_name: "Entity"),
    documents: Field::HasMany,
    employees: Field::HasMany,
    investors: Field::HasMany,
    investees: Field::HasMany,
    entity_setting: Field::HasOne,
    investments: Field::HasMany,
    id: Field::Number,
    name: Field::String,
    pan: Field::String,
    primary_email: Field::String,
    sub_domain: Field::String,
    domain: Field::String,
    url: Field::String,
    category: Field::String,
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
    active: Field::BooleanEmoji,
    activity_docs_required_for_completion: Field::BooleanEmoji,
    activity_details_required_for_na: Field::BooleanEmoji,
    entity_type: Field::Select.with_options(collection: Entity::TYPES),
    currency: Field::Select.with_options(collection: ENV["CURRENCY"].split(",")),
    tracking_currency: Field::Select.with_options(collection: ENV["CURRENCY"].split(",")),
    created_by: Field::Number,
    investor_categories: Field::String,
    instrument_types: Field::String,
    permissions: ActiveFlagField,
    customization_flags: ActiveFlagField,
    support_agents: ActiveFlagField,
    enabled_integrations: ActiveFlagField,
    white_label: Field::BooleanEmoji,
    custom_css: Field::String
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    name
    primary_email
    entity_type
    permissions
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    id
    name
    pan
    primary_email
    parent_entity
    sub_domain
    domain
    white_label
    custom_css
    url
    category
    permissions
    support_agents
    enabled_integrations
    customization_flags
    created_at
    updated_at
    active
    currency
    tracking_currency
    entity_type
    created_by
    investor_categories
    instrument_types
    employees
    investors
    investees
    entity_setting
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  FORM_ATTRIBUTES = %i[
    name
    pan
    primary_email
    parent_entity
    sub_domain
    domain
    white_label
    custom_css
    url
    currency
    tracking_currency
    category
    active
    entity_type
    investor_categories
    instrument_types
    activity_docs_required_for_completion
    activity_details_required_for_na
    permissions
    support_agents
    enabled_integrations
    customization_flags
    entity_setting

  ].freeze

  # FORM_TABS
  # The admin entity form (admin/entities/_form) holds some 80 fields: the entity's own plus the ones of its
  # entity_setting. As one page, finding a field meant scrolling past all the others, so they are grouped into tabs.
  # `entity` lists FORM_ATTRIBUTES here, `setting` those of EntitySettingDashboard. This only decides where a field
  # sits: a field added to either FORM_ATTRIBUTES but not here still shows, in an "Other" tab (see .form_tabs).
  FORM_TABS = [
    { key: "general", label: "General", icon: "ti-building",
      entity: %i[name pan primary_email entity_type parent_entity category url active currency tracking_currency
                 investor_categories instrument_types activity_docs_required_for_completion activity_details_required_for_na],
      setting: %i[regulatory_env month_offset_for_fy test_account trial trial_end_date] },
    { key: "features", label: "Features", icon: "ti-toggle-right",
      entity: %i[permissions customization_flags support_agents enabled_integrations],
      setting: %i[custom_flags] },
    { key: "branding", label: "Branding", icon: "ti-palette",
      entity: %i[sub_domain domain white_label custom_css],
      setting: %i[document_colors] },
    { key: "messaging", label: "Email & WhatsApp", icon: "ti-mail",
      entity: [],
      setting: %i[mailbox from_email reply_to cc sandbox sandbox_emails email_delay_seconds notification_retention_months
                  weekly_task_digest_enabled whatsapp_endpoint whatsapp_token whatsapp_templates] },
    { key: "kyc", label: "KYC & eSign", icon: "ti-id",
      entity: [],
      setting: %i[pan_verification bank_verification aml_enabled kyc_doc_first_wizard fi_code kyc_bank_account_types
                  esign_provider stamp_paper_tags digio_client_id digio_client_secret digio_cutover_date] },
    { key: "funds", label: "Funds & KPIs", icon: "ti-chart-bar",
      entity: [],
      setting: %i[call_basis append_to_commitment_agreement snapshot_frequency_months last_snapshot_on formula_tag_list
                  value_bridge_cols portflio_expense_account_entry_filter kpi_reminder_frequency kpi_reminder_before
                  kpi_days_to_report] },
    { key: "ai", label: "AI & Jarvis", icon: "ti-robot",
      entity: [],
      setting: %i[default_llm_model openai_api_key gemini_api_key anthropic_api_key openrouter_api_key
                  jarvis_front_door jarvis_voice_enabled jarvis_changes_allowed jarvis_stage_allowed jarvis_slow_brain_model
                  jarvis_sessions_per_day jarvis_lookups_per_session jarvis_lookups_per_minute jarvis_retention_days
                  jarvis_deep_runs_per_day jarvis_deep_lookups_per_run support_questions_per_day
                  outbox_drafts_per_day outbox_sends_per_day] },
    { key: "backups", label: "DB Dumps", icon: "ti-database",
      entity: [],
      setting: %i[db_dumps_enable db_dumps_email_enabled db_dumps_frequency db_dumps_interval db_dumps_custom_days
                  db_dumps_retention_period] }
  ].freeze

  # The tabs for the fields the form is about to show. Anything FORM_TABS does not place goes to a last "Other" tab,
  # so forgetting to place a new field can never hide it from the form.
  #
  # @param entity_attributes [Array<Symbol>] the entity fields on the form
  # @param setting_attributes [Array<Symbol>] the entity_setting fields on the form
  # @return [Array<Hash>] tabs with :key, :label, :icon, :entity and :setting; empty tabs are left out
  def self.form_tabs(entity_attributes, setting_attributes)
    tabs = FORM_TABS.map { |tab| tab.merge(entity: tab[:entity] & entity_attributes, setting: tab[:setting] & setting_attributes) }
    tabs << { key: "other", label: "Other", icon: "ti-dots",
              entity: entity_attributes - FORM_TABS.flat_map { |tab| tab[:entity] },
              setting: setting_attributes - FORM_TABS.flat_map { |tab| tab[:setting] } }
    tabs.reject { |tab| tab[:entity].empty? && tab[:setting].empty? }
  end

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an options to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = {}.freeze

  # Overwrite this method to customize how entities are displayed
  # across all pages of the admin dashboard.
  #
  def display_resource(entity)
    entity.name
  end

  def permitted_attributes(action = nil)
    # This is to enable the custom_flags field to be editable
    super + [{ permissions: [], customization_flags: [], support_agents: [], enabled_integrations: [] }] # -- Adding our now removed field to the permitted list
  end
end
