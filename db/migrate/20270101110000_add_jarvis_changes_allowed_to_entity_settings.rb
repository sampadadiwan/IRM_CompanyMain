# The firm's switch for Jarvis making changes. On by default, so nothing changes for a firm that already has Jarvis; off, Jarvis only answers.
class AddJarvisChangesAllowedToEntitySettings < ActiveRecord::Migration[8.1]
  def change
    add_column :entity_settings, :jarvis_changes_allowed, :boolean, null: false, default: true
  end
end
