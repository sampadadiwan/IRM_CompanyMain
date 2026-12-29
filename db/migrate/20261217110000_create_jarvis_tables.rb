# Jarvis voice spike (Phase 0): the server's record of a sitting, its turns and its lookups.
# openspec/changes/add-jarvis-voice-spike (lld.md > Schema Detail). Three new empty tables, no backfill.
class CreateJarvisTables < ActiveRecord::Migration[8.1]
  def change
    create_table :jarvis_sessions do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true, index: false
      t.string :status, limit: 10, null: false, default: "open"
      t.datetime :expires_at, null: false
      t.datetime :ended_at
      t.string :live_model, limit: 80, null: false
      t.integer :lookups_count, null: false, default: 0
      # D9 — the firm's allowance when the session started; a change applies from the next session
      t.integer :lookup_limit, null: false
      t.integer :minute_limit, null: false
      t.timestamps
      t.index %i[entity_id status]
      t.index %i[user_id created_at]
    end

    create_table :jarvis_turns do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :jarvis_session, null: false, foreign_key: true, index: false
      t.integer :turn_seq, null: false
      t.text :heard_text
      t.text :spoken_text
      t.integer :first_word_ms
      t.integer :total_ms
      t.string :figure_check, limit: 10, null: false, default: "none"
      t.datetime :created_at, null: false
      t.index %i[jarvis_session_id turn_seq], unique: true
      t.index :created_at
    end

    create_table :jarvis_lookups do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :jarvis_session, null: false, foreign_key: true, index: false
      t.integer :turn_seq, null: false
      t.string :call_ref, limit: 64, null: false
      t.string :tool_name, limit: 80, null: false
      t.string :args_summary, limit: 255, null: false, default: ""
      t.string :outcome, limit: 10, null: false
      t.string :reason, limit: 60
      t.integer :row_count
      t.json :figures
      t.integer :duration_ms
      t.datetime :created_at, null: false
      t.index %i[jarvis_session_id call_ref], unique: true
      t.index %i[jarvis_session_id turn_seq]
      t.index :created_at
    end
  end
end
