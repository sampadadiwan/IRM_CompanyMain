# WhatsApp assistant, Phase 2 (openspec/changes/whatsapp-assistant-trust, design D11): every inbound WhatsApp
# message — and every drain of the per-number inbox — loads all logins on the sender's number. users had no
# phone index, so each message scanned the table. Non-unique: several logins may share one number (design D2).
class AddIndexUsersOnCallCodeAndPhone < ActiveRecord::Migration[8.1]
  def change
    add_index :users, %i[call_code phone], name: "index_users_on_call_code_and_phone"
  end
end
