# frozen_string_literal: true

# Drops cs_judge_enabled and cs_judge_model from entity_settings
# after data has been migrated to support_agents.json_fields.
class DropCsJudgeColumnsFromEntitySettings < ActiveRecord::Migration[8.0]
  def up
    change_table :entity_settings, bulk: true do |t|
      t.remove :cs_judge_enabled
      t.remove :cs_judge_model
    end
  end

  def down
    change_table :entity_settings, bulk: true do |t|
      t.boolean :cs_judge_enabled, default: true, null: false
      t.string :cs_judge_model, null: true
    end
  end
end
