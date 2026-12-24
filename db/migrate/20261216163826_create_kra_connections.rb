# One fund's login at CVL KRA, for KRA lookups that go straight to CVL's API instead of through Digio.
# openspec/changes/archive/2026-12-24-kra-direct-cvl
class CreateKraConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :kra_connections do |t|
      t.references :entity, null: false, foreign_key: true, index: { unique: true }
      t.string :environment, limit: 10, null: false, default: "live"
      t.string :status, limit: 20, null: false, default: "untested"
      t.string :username, limit: 100, null: false
      t.string :pos_code, limit: 50, null: false
      t.text :password, null: false
      t.text :api_key, null: false
      t.text :aes_key, null: false
      t.text :token
      t.datetime :token_expires_at
      t.datetime :last_tested_at
      t.string :last_test_message
      t.date :setup_alerted_on
      t.timestamps
    end
  end
end
