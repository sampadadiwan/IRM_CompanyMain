require "administrate/base_dashboard"

class EntitySettingDashboard < Administrate::BaseDashboard
  # ATTRIBUTE_TYPES
  # a hash that describes the type of each of the model's fields.
  #
  # Each different type represents an Administrate::Field object,
  # which determines how the attribute is displayed
  # on pages throughout the dashboard.
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    custom_dashboards: Field::String,
    mailbox: Field::String,
    kpi_reminder_before: Field::Number,
    kpi_days_to_report: Field::Number,
    kpi_reminder_frequency: Field::String,
    sandbox: Field::BooleanEmoji,
    sandbox_emails: Field::String,
    custom_flags: ActiveFlagField,
    from_email: Field::String,
    reply_to: Field::String,
    cc: Field::String,
    bank_verification: Field::BooleanEmoji,
    pan_verification: Field::BooleanEmoji,
    aml_enabled: Field::BooleanEmoji,
    fi_code: Field::String,
    stamp_paper_tags: Field::String,
    entity: Field::BelongsTo,
    last_snapshot_on: Field::Date,
    snapshot_frequency_months: Field::Number,
    email_delay_seconds: Field::Number,
    whatsapp_templates: JsonField,
    whatsapp_token: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    whatsapp_endpoint: Field::String,
    notification_retention_months: Field::Number,
    trial: Field::BooleanEmoji,
    trial_end_date: Field::Date,
    call_basis: Field::String,
    esign_provider: Field::String,
    digio_client_id: Field::String,
    digio_client_secret: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    digio_cutover_date: Field::DateTime,
    created_at: Field::DateTime,
    updated_at: Field::DateTime,
    append_to_commitment_agreement: Field::String,
    regulatory_env: Field::String,
    formula_tag_list: Field::String,
    value_bridge_cols: Field::String,
    test_account: Field::BooleanEmoji,
    portflio_expense_account_entry_filter: Field::String,
    kyc_bank_account_types: Field::String,
    kyc_doc_first_wizard: Field::BooleanEmoji,
    openai_api_key: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    gemini_api_key: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    anthropic_api_key: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    openrouter_api_key: EncryptedSecretField, # M3 (OWASP 2026-11): masked, with an "encrypted" hint
    default_llm_model: Field::String,
    month_offset_for_fy: Field::Number,
    weekly_task_digest_enabled: Field::BooleanEmoji,
    db_dumps_enable: Field::BooleanEmoji,
    db_dumps_retention_period: Field::Number,
    db_dumps_email_enabled: Field::BooleanEmoji,
    db_dumps_frequency: Field::Select.with_options(collection: EntitySetting.db_dumps_frequency.options),
    db_dumps_interval: Field::Number,
    db_dumps_custom_days: Field::String,
    document_colors: JsonField,
    # Jarvis allowances (design D9): blank = default; super admins only (Admin::EntitiesController#update)
    jarvis_sessions_per_day: JarvisAllowanceField,
    jarvis_lookups_per_session: JarvisAllowanceField,
    jarvis_lookups_per_minute: JarvisAllowanceField,
    jarvis_retention_days: JarvisAllowanceField,
    # Agent outbox allowances (add-jarvis-outbox D37): blank = 200 a day; super admins only
    outbox_drafts_per_day: Field::Number,
    outbox_sends_per_day: Field::Number,
    # Jarvis slow brain (add-jarvis-slow-brain D36, D47): the front door, the voice switch, the pinned deep model and the three deep-answer
    # allowances. Super admins only (Admin::EntitiesController#update); the model's own validations give the messages.
    jarvis_front_door: LabelledSelectField.with_options(
      collection: [["Support Assistant window only", "support_assistant"], ["Both (window and Jarvis panel)", "both"], ["Jarvis only", "jarvis"]],
      include_blank: false
    ),
    jarvis_voice_enabled: JarvisToggleField.with_options(hint: "Off: Jarvis answers by typing only and needs no Gemini key. On is the default."),
    # JarvisChanges: the firm's switch for Jarvis making changes; super admins only
    jarvis_changes_allowed: JarvisToggleField.with_options(hint: "Off: Jarvis only answers questions. It can't suggest plans, distribution changes or Outbox reminders for this firm, and open cards can't be approved. Off is the default."),
    jarvis_slow_brain_model: LabelledSelectField.with_options(
      collection: ->(field) { [["Default (Gemini Helium, then the next model the firm has a key for)", ""]] + field.resource.available_llm_models.flat_map { |_label, models| models } },
      include_blank: false
    ),
    jarvis_deep_runs_per_day: JarvisAllowanceField,
    jarvis_deep_lookups_per_run: JarvisAllowanceField,
    support_questions_per_day: JarvisAllowanceField,
    # add-jarvis-wow D70: stage mode (full-screen Jarvis for demos) is only for firms CapHive has allowed; super admins only
    jarvis_stage_allowed: JarvisToggleField.with_options(hint: "On: users of this firm may open Jarvis on stage (full screen, /jarvis/stage). Only for demo firms; real client data must never be shown on stage.")
  }.freeze

  # COLLECTION_ATTRIBUTES
  # an array of attributes that will be displayed on the model's index page.
  #
  # By default, it's limited to four items to reduce clutter on index pages.
  # Feel free to add, remove, or rearrange items.
  COLLECTION_ATTRIBUTES = %i[
    id
    bank_verification
    pan_verification
    aml_enabled
    fi_code
    stamp_paper_tags
    entity
    snapshot_frequency_months
    last_snapshot_on
    sandbox
    sandbox_emails
    from_email
    reply_to
    cc
    custom_dashboards
  ].freeze

  # SHOW_PAGE_ATTRIBUTES
  # an array of attributes that will be displayed on the model's show page.
  SHOW_PAGE_ATTRIBUTES = %i[
    id
    entity
    mailbox
    test_account
    regulatory_env
    custom_dashboards
    sandbox
    sandbox_emails
    from_email
    reply_to
    cc
    notification_retention_months
    email_delay_seconds
    pan_verification
    bank_verification
    aml_enabled
    fi_code
    stamp_paper_tags
    esign_provider
    digio_client_id
    digio_client_secret
    digio_cutover_date
    snapshot_frequency_months
    last_snapshot_on
    trial
    trial_end_date
    call_basis
    kpi_reminder_frequency
    kpi_reminder_before
    kpi_days_to_report
    append_to_commitment_agreement
    whatsapp_templates
    whatsapp_token
    whatsapp_endpoint
    formula_tag_list
    custom_flags
    value_bridge_cols
    portflio_expense_account_entry_filter
    kyc_bank_account_types
    kyc_doc_first_wizard
    openai_api_key
    gemini_api_key
    anthropic_api_key
    openrouter_api_key
    default_llm_model
    month_offset_for_fy
    weekly_task_digest_enabled
    db_dumps_enable
    db_dumps_retention_period
    db_dumps_email_enabled
    db_dumps_frequency
    db_dumps_interval
    db_dumps_custom_days
    document_colors
    jarvis_sessions_per_day
    jarvis_lookups_per_session
    jarvis_lookups_per_minute
    jarvis_retention_days
    jarvis_front_door
    jarvis_voice_enabled
    jarvis_changes_allowed
    jarvis_slow_brain_model
    jarvis_deep_runs_per_day
    jarvis_deep_lookups_per_run
    support_questions_per_day
    jarvis_stage_allowed
    outbox_drafts_per_day
    outbox_sends_per_day
    created_at
    updated_at
  ].freeze

  # FORM_ATTRIBUTES
  # an array of attributes that will be displayed
  # on the model's form (`new` and `edit`) pages.
  FORM_ATTRIBUTES = %i[
    mailbox
    regulatory_env
    test_account
    sandbox
    sandbox_emails
    from_email
    cc
    notification_retention_months
    reply_to
    email_delay_seconds
    bank_verification
    pan_verification
    aml_enabled
    fi_code
    stamp_paper_tags
    esign_provider
    digio_client_id
    digio_client_secret
    digio_cutover_date
    last_snapshot_on
    snapshot_frequency_months
    whatsapp_templates
    whatsapp_token
    whatsapp_endpoint
    trial
    trial_end_date
    call_basis
    kpi_reminder_frequency
    kpi_reminder_before
    kpi_days_to_report
    append_to_commitment_agreement
    formula_tag_list
    value_bridge_cols
    portflio_expense_account_entry_filter
    kyc_bank_account_types
    kyc_doc_first_wizard
    openai_api_key
    gemini_api_key
    anthropic_api_key
    openrouter_api_key
    default_llm_model
    month_offset_for_fy
    weekly_task_digest_enabled
    db_dumps_enable
    db_dumps_retention_period
    db_dumps_email_enabled
    db_dumps_frequency
    db_dumps_interval
    db_dumps_custom_days
    document_colors
    jarvis_sessions_per_day
    jarvis_lookups_per_session
    jarvis_lookups_per_minute
    jarvis_retention_days
    jarvis_front_door
    jarvis_voice_enabled
    jarvis_changes_allowed
    jarvis_slow_brain_model
    jarvis_deep_runs_per_day
    jarvis_deep_lookups_per_run
    support_questions_per_day
    jarvis_stage_allowed
    outbox_drafts_per_day
    outbox_sends_per_day
    custom_flags
  ].freeze

  # COLLECTION_FILTERS
  # a hash that defines filters that can be used while searching via the search
  # field of the dashboard.
  #
  # For example to add an option to search for open resources by typing "open:"
  # in the search field:
  #
  #   COLLECTION_FILTERS = {
  #     open: ->(resources) { resources.where(open: true) }
  #   }.freeze
  COLLECTION_FILTERS = {}.freeze

  # Overwrite this method to customize how entity settings are displayed
  # across all pages of the admin dashboard.
  #
  def display_resource(entity_setting)
    "#{entity_setting.entity.name} Settings"
  end

  def permitted_attributes(action = nil)
    # This is to enable the custom_flags field to be editable
    super + [{ custom_flags: [] }] # -- Adding our now removed field to the permitted list
  end
end
