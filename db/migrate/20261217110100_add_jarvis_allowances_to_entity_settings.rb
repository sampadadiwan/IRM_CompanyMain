# Jarvis voice spike, design D9: a firm's own Jarvis allowances. NULL = the default in JarvisLimits::DEFAULTS, so a
# change to a default reaches every firm without a data migration. One row per firm: instant add, no backfill.
class AddJarvisAllowancesToEntitySettings < ActiveRecord::Migration[8.1]
  def change
    change_table :entity_settings, bulk: true do |t|
      t.integer :jarvis_sessions_per_day
      t.integer :jarvis_lookups_per_session
      t.integer :jarvis_lookups_per_minute
      t.integer :jarvis_retention_days
    end
  end
end
