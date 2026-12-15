# H49 — a conversation the user deletes is only marked: it leaves their window, its link and its PDF, and
# stays for CapHive support (openspec/changes/add-support-assistant/business-rules.md).
class AddDeletedAtToAgentChatSessions < ActiveRecord::Migration[8.1]
  def change
    change_table :agent_chat_sessions, bulk: true do |t|
      t.datetime :deleted_at
      t.index :deleted_at
    end
  end
end
