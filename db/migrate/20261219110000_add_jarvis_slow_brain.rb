# Jarvis slow brain (openspec/changes/add-jarvis-slow-brain, lld.md > Schema Detail, plus the owner's 2026-12-18 deep-dive
# decision): one row per deep investigation, one row per offer to dig deeper, the route on each turn and the per-firm switches.
class AddJarvisSlowBrain < ActiveRecord::Migration[8.1]
  def change
    create_table :jarvis_deep_runs do |t|
      t.references :entity, null: false, index: false
      t.references :user, null: false, index: false
      t.references :jarvis_session, null: false, index: false
      t.integer :turn_seq, null: false
      t.text :question, null: false
      t.string :question_type, limit: 1, null: false, default: "C"
      t.string :route_source, limit: 12, null: false
      t.string :playbook, limit: 40
      t.string :profile, limit: 8, null: false, default: "full"
      t.string :status, limit: 10, null: false, default: "queued"
      t.boolean :quick, null: false, default: false
      t.boolean :needs_review, null: false, default: false
      t.boolean :long_announced, null: false, default: false
      # Owner decision 2026-12-18: the Cancel button and "stop" by voice set this; the job reads it between steps
      t.boolean :cancel_requested, null: false, default: false
      t.string :failure, limit: 40
      t.string :model, limit: 80, null: false
      t.string :request_id, limit: 36, null: false
      t.bigint :agent_chat_message_id
      t.bigint :jarvis_deep_offer_id
      t.json :page_ref
      t.json :steps
      t.text :spoken_text
      t.json :key_points
      t.json :key_figures
      t.string :verdict, limit: 80
      t.datetime :started_at
      t.datetime :model_started_at
      t.datetime :finished_at
      t.datetime :delivered_at
      t.timestamps
    end
    add_index :jarvis_deep_runs, %i[user_id created_at]
    add_index :jarvis_deep_runs, %i[user_id status]
    add_index :jarvis_deep_runs, %i[entity_id created_at]
    add_index :jarvis_deep_runs, :request_id, unique: true
    add_index :jarvis_deep_runs, %i[jarvis_session_id turn_seq]

    create_table :jarvis_deep_offers do |t|
      t.references :entity, null: false, index: false
      t.references :user, null: false, index: false
      t.references :jarvis_session, null: false, index: false
      t.integer :turn_seq, null: false
      t.text :question, null: false
      t.string :question_type, limit: 1, null: false, default: "C"
      t.string :route_source, limit: 12, null: false
      t.string :playbook, limit: 40
      t.json :page_ref
      t.string :status, limit: 10, null: false, default: "offered"
      t.datetime :expires_at, null: false
      t.bigint :jarvis_deep_run_id
      t.timestamps
    end
    add_index :jarvis_deep_offers, %i[user_id status]
    add_index :jarvis_deep_offers, %i[jarvis_session_id turn_seq]
    add_index :jarvis_deep_offers, %i[entity_id created_at]

    change_table :jarvis_turns, bulk: true do |t|
      t.string :question_type, limit: 1
      t.string :route_source, limit: 12
      t.bigint :jarvis_deep_run_id
    end

    change_table :entity_settings, bulk: true do |t|
      t.string :jarvis_front_door, limit: 20, null: false, default: "support_assistant"
      t.boolean :jarvis_voice_enabled, null: false, default: true
      t.integer :jarvis_deep_runs_per_day
      t.integer :jarvis_deep_lookups_per_run
      t.integer :support_questions_per_day
      t.string :jarvis_slow_brain_model, limit: 80
    end
  end
end
