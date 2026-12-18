# One proposal to send / hold / discard a set of outbox drafts, and the confirmation that settled it
# (openspec/changes/add-jarvis-outbox, design D29, lld.md > Schema Detail). Never audited: the row IS the audit.
class CreateAgentOutboxApprovals < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_outbox_approvals do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :status, limit: 12, null: false, default: "proposed"
      t.string :source, limit: 8, null: false
      t.bigint :jarvis_session_id
      t.integer :turn_seq
      # [[message_id, content_hash], ...] — at most 50 pairs in all
      t.json :send_items
      t.json :hold_items
      t.json :discard_items
      t.string :digest, limit: 64, null: false
      t.binary :nonce, limit: 32, null: false
      t.string :challenge, limit: 64, null: false
      t.datetime :challenge_expires_at, null: false
      t.string :confirmation_method, limit: 12
      t.references :webauthn_credential, foreign_key: { on_delete: :nullify }
      t.integer :code_attempts, null: false, default: 0
      t.json :result
      t.string :ip, limit: 45
      t.string :user_agent, limit: 255
      t.datetime :confirmed_at
      t.timestamps
      t.index %i[user_id status]
      t.index %i[entity_id confirmed_at]
    end
  end
end
