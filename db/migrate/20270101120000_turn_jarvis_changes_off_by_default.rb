# Jarvis makes changes only at firms CapHive has switched it on for (JarvisChanges). The column was added a moment ago with "on" as its
# default and no firm has chosen yet, so every row goes to "off" too.
class TurnJarvisChangesOffByDefault < ActiveRecord::Migration[8.1]
  def up
    change_column_default :entity_settings, :jarvis_changes_allowed, from: true, to: false
    execute "UPDATE entity_settings SET jarvis_changes_allowed = FALSE"
  end

  # The firms' own values stay: which of them were on before is not known
  def down
    change_column_default :entity_settings, :jarvis_changes_allowed, from: false, to: true
  end
end
