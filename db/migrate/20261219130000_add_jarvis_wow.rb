# Jarvis wow (openspec/changes/add-jarvis-wow, lld.md > Schema Detail): the references the briefing sweep notes in the background,
# the IC deck snapshots, the "heard" marker and surface on a session, the briefing switches on the house rules and CapHive's
# per-firm "allowed on stage" switch. All new tables are small; the added columns sit on small tables.
class AddJarvisWow < ActiveRecord::Migration[8.1]
  def change
    # One row per thing worth a briefing line: a reference only, never a figure or a name (D61). Unique (entity, dedupe_key) is what
    # makes every sweep re-run harmless (E401).
    create_table :jarvis_briefing_events do |t|
      t.references :entity, null: false, index: false, foreign_key: true
      t.string :kind, limit: 20, null: false
      t.string :subject_type, limit: 40, null: false
      t.bigint :subject_id, null: false
      t.bigint :fund_id
      t.datetime :occurred_at, null: false
      t.string :dedupe_key, limit: 80, null: false
      t.timestamps
    end
    add_index :jarvis_briefing_events, %i[entity_id occurred_at]
    add_index :jarvis_briefing_events, %i[entity_id dedupe_key], unique: true

    # IC deck: up to three slides copied from this sitting's answers (D67, D69); built in a later phase, created now so the
    # schema is changed once.
    create_table :jarvis_decks do |t|
      t.references :entity, null: false, index: false, foreign_key: true
      t.references :user, null: false, index: false, foreign_key: true
      t.references :jarvis_session, null: false, index: false, foreign_key: true
      t.string :title, limit: 120, null: false
      t.string :status, limit: 10, null: false, default: "draft"
      t.json :slides, null: false
      t.datetime :reviewed_at
      t.references :reviewed_by, index: false, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :jarvis_decks, %i[user_id created_at]
    add_index :jarvis_decks, :created_at

    add_column :jarvis_sessions, :briefed_through, :datetime
    add_column :jarvis_sessions, :surface, :string, limit: 10, null: false, default: "inline"

    # MySQL cannot give a JSON column a literal default, so the empty list is the model's (as for `preferences`)
    add_column :jarvis_house_rules, :briefing_kinds, :json
    add_column :jarvis_house_rules, :briefing_large_amount, :decimal, precision: 20, scale: 2, null: false, default: 10_000_000
    add_column :jarvis_house_rules, :briefing_swept_at, :datetime

    add_column :entity_settings, :jarvis_stage_allowed, :boolean, null: false, default: false
  end
end
