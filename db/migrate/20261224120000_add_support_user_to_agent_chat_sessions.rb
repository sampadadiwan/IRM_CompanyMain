# CapHive support's own Support Assistant conversations while signed in as a client ("Login as"): the client is still
# the analyst (the lookups run with the client's access), and support_user_id says whose conversation it is. Empty for
# every conversation a person has as themselves (AgentChatSession.owned_by).
class AddSupportUserToAgentChatSessions < ActiveRecord::Migration[8.1]
  def change
    add_reference :agent_chat_sessions, :support_user, null: true, foreign_key: { to_table: :users }
  end
end
