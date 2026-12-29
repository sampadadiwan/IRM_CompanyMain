# frozen_string_literal: true

# add-jarvis-console (owner, 2026-12-18): a turn keeps what Jarvis put on screen (screen_snapshot, data not HTML) and whether the
# user cut it off before an answer (outcome = "interrupted"; null for an answered turn).
class AddScreenSnapshotAndOutcomeToJarvisTurns < ActiveRecord::Migration[8.1]
  def change
    change_table :jarvis_turns, bulk: true do |t|
      t.json :screen_snapshot
      t.string :outcome, limit: 12
    end
  end
end
