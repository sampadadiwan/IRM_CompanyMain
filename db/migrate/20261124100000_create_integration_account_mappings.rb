# xero-connector D6: another system's accounts and which CapHive target (a KPI mapping) each feeds
class CreateIntegrationAccountMappings < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_account_mappings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :external_id, limit: 64, null: false
      t.string :code, limit: 20
      t.string :name, limit: 150
      t.string :account_type, limit: 30
      t.string :account_class, limit: 20
      t.string :target_type, limit: 40
      t.bigint :target_id
      t.string :status, limit: 10, null: false, default: "unmapped"
      t.decimal :latest_amount, precision: 20, scale: 2
      t.date :latest_period
      t.timestamps
    end
    add_index :integration_account_mappings, %i[integration_connection_id external_id], unique: true, name: "idx_integration_account_mappings_external"
    add_index :integration_account_mappings, %i[integration_connection_id status], name: "idx_integration_account_mappings_status"
    add_index :integration_account_mappings, %i[target_type target_id], name: "idx_integration_account_mappings_target"
  end
end
