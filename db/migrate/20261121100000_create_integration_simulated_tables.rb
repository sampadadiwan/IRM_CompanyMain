# Simulated systems (openspec/changes/integration-simulated-systems, design D5):
# - integration_simulated_records: the records of each simulated connection's fake vendor product
#   (Slack channels and messages now; Salesforce accounts later).
# - integration_simulated_api_calls: every request between CapHive and a mocked vendor API, in both
#   directions, with secrets masked.
class CreateIntegrationSimulatedTables < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_simulated_records do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :record_type, limit: 60, null: false
      t.string :external_id, limit: 64, null: false
      t.json :fields, null: false
      t.string :origin, limit: 10, null: false
      t.references :created_by, foreign_key: { to_table: :users }
      t.references :updated_by, foreign_key: { to_table: :users }
      t.datetime :deleted_at
      t.timestamps
      t.index %i[integration_connection_id record_type external_id], unique: true, name: "idx_sim_records_on_external"
      t.index %i[integration_connection_id record_type updated_at], name: "idx_sim_records_on_changed"
    end

    create_table :integration_simulated_api_calls do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, foreign_key: true, index: false
      t.string :direction, limit: 10, null: false, default: "outbound"
      t.string :http_method, limit: 10, null: false
      t.string :url, limit: 2048, null: false
      t.json :request_headers
      t.text :request_body
      t.integer :status, null: false
      t.json :response_headers
      t.text :response_body
      t.integer :duration_ms, null: false, default: 0
      t.string :fault_applied, limit: 20
      t.timestamps
      t.index %i[integration_connection_id id], name: "idx_sim_api_calls_on_connection"
    end
  end
end
