# One investor message drafted by an AI agent, from drafting to sent (openspec/changes/add-jarvis-outbox, design card ③,
# lld.md > Schema Detail). open_slot is 1 while the draft is open (pending / held) and NULL once closed; the unique index
# over it lets only one open draft exist per record and kind, because NULLs never collide.
class CreateAgentOutboxMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_outbox_messages do |t|
      t.references :entity, null: false, foreign_key: true
      t.string :kind, limit: 40, null: false
      t.string :record_type, limit: 40, null: false
      t.bigint :record_id, null: false
      t.references :investor, null: false, foreign_key: true
      t.references :fund, foreign_key: true
      t.string :batch_ref, limit: 12, null: false
      t.string :status, limit: 12, null: false, default: "pending"
      t.integer :open_slot, limit: 1, default: 1
      t.string :status_reason, limit: 30
      t.string :status_detail, limit: 255
      t.text :note
      t.string :note_author, limit: 5
      t.json :quoted_figures
      t.json :recipient_user_ids
      t.string :content_hash, limit: 64, null: false
      t.string :source, limit: 20, null: false
      t.references :requested_by, null: false, foreign_key: { to_table: :users }
      t.bigint :jarvis_session_id
      t.integer :turn_seq
      t.references :approval, foreign_key: { to_table: :agent_outbox_approvals }
      t.datetime :expires_at, null: false
      t.datetime :approved_at
      t.datetime :sent_at
      t.integer :lock_version, null: false, default: 0
      t.datetime :deleted_at, index: true
      t.timestamps
      t.index %i[entity_id batch_ref]
      t.index %i[entity_id status created_at]
      t.index %i[status expires_at]
      t.index %i[entity_id approved_at]
      t.index %i[record_type record_id]
      t.index %i[entity_id kind record_type record_id open_slot], unique: true, name: "index_agent_outbox_messages_open_slot"
    end
  end
end
