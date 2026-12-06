# Support Assistant read log (openspec/changes/add-support-assistant, card ⑧): one row per tool call the
# assistant made — which tool, a short argument summary, the outcome — never file contents or data rows.
# Kept 90 days (SupportAssistantReadRetentionJob). Append-only, so no updated_at; no foreign keys, so
# retention and user/entity clean-ups delete freely (as support_console_queries' user/entity).
class CreateSupportAssistantReads < ActiveRecord::Migration[8.1]
  def change
    create_table :support_assistant_reads do |t|
      t.bigint :user_id, null: false
      t.bigint :entity_id, null: false
      t.bigint :agent_chat_session_id
      t.bigint :agent_chat_message_id
      t.string :request_id, limit: 64
      t.string :tool, limit: 60, null: false
      t.string :argument_summary, limit: 255
      t.string :outcome, limit: 10, null: false
      t.string :reason, limit: 60
      t.boolean :flagged, default: false, null: false
      t.string :code_rev, limit: 64, null: false
      t.datetime :created_at, null: false
      # daily denial count per user (E27)
      t.index %i[user_id created_at]
      # admin list per firm, newest first
      t.index %i[entity_id created_at]
      # admin "Flagged" filter (H18)
      t.index %i[flagged created_at]
      t.index :agent_chat_session_id
      # joins a turn's reads to its answer
      t.index :request_id
    end
  end
end
