# Per-firm daily allowances for the agent outbox (design D37): blank = 200. Only CapHive super admins can set them.
class AddOutboxAllowancesToEntitySettings < ActiveRecord::Migration[8.1]
  def change
    change_table :entity_settings, bulk: true do |t|
      t.integer :outbox_drafts_per_day
      t.integer :outbox_sends_per_day
    end
  end
end
