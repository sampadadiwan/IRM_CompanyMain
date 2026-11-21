# xero-connector D2: links a founder opens to connect their company's system without a CapHive account
class CreateIntegrationConnectLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_connect_links do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :investor, null: false, foreign_key: true
      t.string :provider, limit: 30, null: false
      t.string :email, null: false
      t.string :token_digest, limit: 64, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.datetime :replaced_at
      t.boolean :simulated, null: false, default: false
      t.references :sent_by, foreign_key: { to_table: :users }
      t.references :integration_connection, foreign_key: true
      t.timestamps
    end
    add_index :integration_connect_links, :token_digest, unique: true
    add_index :integration_connect_links, %i[investor_id provider]
  end
end
