# Per-firm on/off for each integration (openspec/changes/integration-entitlements): a bit per connector, set by
# CapHive support on the entity. Firms that already have Integrations on keep every connector they could use
# before, so nothing they have connected stops on deploy; new firms start with every connector off.
class AddEnabledIntegrationsToEntities < ActiveRecord::Migration[8.1]
  # The position of enable_integrations in EntityEnabled's permissions list (flag_shih_tzu: bit 2**index)
  ENABLE_INTEGRATIONS_BIT = 1 << 41
  # Every connector bit (EntityEnabled :enabled_integrations, 14 connectors)
  ALL = (1 << 14) - 1

  def up
    add_column :entities, :enabled_integrations, :bigint, default: 0, null: false
    # "Ask to enable" requests: { connector key => { "at" => ISO time, "by" => user id } }
    add_column :entity_settings, :integration_enable_requests, :json
    execute "UPDATE entities SET enabled_integrations = #{ALL} WHERE (permissions & #{ENABLE_INTEGRATIONS_BIT}) <> 0"
  end

  def down
    remove_column :entity_settings, :integration_enable_requests
    remove_column :entities, :enabled_integrations
  end
end
