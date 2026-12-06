# frozen_string_literal: true

require "administrate/base_dashboard"

# Admin › Support Assistant Reads: every lookup the Support Assistant made — the tool, a short summary
# of what it asked for, and the outcome. Never file contents or data rows. Kept 90 days.
# (openspec/changes/add-support-assistant, card ⑧)
class SupportAssistantReadDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    created_at: Field::DateTime,
    user: Field::BelongsTo,
    entity: Field::BelongsTo,
    agent_chat_session_id: Field::Number,
    agent_chat_message_id: Field::Number,
    request_id: Field::String,
    tool: Field::String,
    argument_summary: Field::String,
    outcome: Field::String,
    reason: Field::String,
    flagged: Field::BooleanEmoji,
    code_rev: Field::String
  }.freeze

  COLLECTION_ATTRIBUTES = %i[created_at user entity tool argument_summary outcome reason flagged code_rev].freeze

  SHOW_PAGE_ATTRIBUTES = %i[
    created_at user entity agent_chat_session_id agent_chat_message_id request_id tool argument_summary outcome reason flagged code_rev
  ].freeze

  FORM_ATTRIBUTES = [].freeze

  COLLECTION_FILTERS = {}.freeze
end
