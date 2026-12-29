# Jarvis Console (Phase 1): per-firm house rules, the rules version a session started with, the split timings and input mode of a
# turn, figure-check notes, and server time / payload size of a lookup. openspec/changes/add-jarvis-console (lld.md > Schema Detail).
# The jarvis_* tables hold days of rows, so the added columns are cheap; every one is nullable or has a default.
class AddJarvisConsole < ActiveRecord::Migration[8.1]
  def change
    # One record per firm (unique entity_id). The preferences default ([]) is set on the model: MySQL cannot give a JSON column
    # a literal default.
    create_table :jarvis_house_rules do |t|
      t.references :entity, null: false, foreign_key: true, index: { unique: true }
      t.string :amount_style, limit: 15, null: false, default: "by_currency"
      t.integer :spoken_decimals, null: false, default: 1
      t.boolean :answer_in_english, null: false, default: false
      t.json :preferences
      t.references :updated_by, foreign_key: { to_table: :users }
      # Trackable (audited + acts_as_paranoid) is on every audited model, as on entity_settings
      t.datetime :deleted_at, index: true
      t.timestamps
    end

    # E128, E164 — the rules in force when the session began (the audit version of its firm's record)
    add_column :jarvis_sessions, :house_rules_version, :integer

    change_table :jarvis_turns, bulk: true do |t|
      t.string :input_mode, limit: 5, null: false, default: "voice"
      t.integer :first_tool_ms
      t.integer :tools_ms
      t.integer :after_tools_ms
      t.json :figure_notes
      # The activity screen lists a firm's turns newest first within a date range
      t.index %i[entity_id created_at]
    end

    change_table :jarvis_lookups, bulk: true do |t|
      t.integer :server_ms
      t.integer :for_model_bytes
    end
  end
end
