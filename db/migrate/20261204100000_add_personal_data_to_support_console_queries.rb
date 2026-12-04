# Support Console "Hide personal data from the AI" (openspec/changes/support-console-no-pii): whether a
# lookup ran with personal data hidden, and how many values it hid. Existing rows hid nothing.
class AddPersonalDataToSupportConsoleQueries < ActiveRecord::Migration[8.1]
  def change
    change_table :support_console_queries, bulk: true do |t|
      t.boolean :hide_pii, default: false, null: false
      t.integer :masked_count, default: 0, null: false
    end
  end
end
