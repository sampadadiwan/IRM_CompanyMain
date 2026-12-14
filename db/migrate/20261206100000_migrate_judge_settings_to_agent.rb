# frozen_string_literal: true

# Copies CS Agent judge settings (enabled + model) from EntitySetting
# to each CustomerSupportAgent's json_fields["judge_config"], enabling
# per-agent judge configuration.
class MigrateJudgeSettingsToAgent < ActiveRecord::Migration[8.0]
  def up
    EntitySetting.where.not(cs_judge_enabled: nil).find_each do |es|
      SupportAgent.where(entity_id: es.entity_id, agent_type: "CustomerSupportAgent").find_each do |agent|
        existing = (agent.json_fields || {}).deep_dup
        existing["judge_config"] = {
          "enabled" => es.cs_judge_enabled == true,
          "model" => es.cs_judge_model
        }
        agent.update!(json_fields: existing)
      end
    end
  end

  def down
    SupportAgent.where(agent_type: "CustomerSupportAgent").find_each do |agent|
      jc = (agent.json_fields || {}).fetch("judge_config", {})
      next if jc.blank?

      es = EntitySetting.find_by(entity_id: agent.entity_id)
      next unless es

      es.update_columns(cs_judge_enabled: jc["enabled"] == true, cs_judge_model: jc["model"])
    end
  end
end
