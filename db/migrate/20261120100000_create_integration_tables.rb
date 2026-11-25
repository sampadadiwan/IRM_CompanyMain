# Integrations foundation (openspec/changes/integration-connections, design Part 4 › Data model):
# - integration_connections: one row per firm ↔ account in another system (Slack channel, Salesforce
#   org, Xero organisation …), with its encrypted grant, health and subscriptions.
# - integration_sync_runs: the Activity log, one row per delivery, test message or pass.
# - integration_record_links: matched records (a CapHive record ↔ its twin in the other system).
class CreateIntegrationTables < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_connections do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.string :owner_type, limit: 30, null: false, default: "Entity"
      t.bigint :owner_id, null: false
      t.string :provider, limit: 30, null: false
      t.string :name, limit: 100, null: false
      t.string :external_account_id, limit: 100
      t.string :external_account_name
      t.string :status, limit: 20, null: false, default: "connected"
      t.text :credentials
      t.datetime :token_expires_at
      t.json :settings
      t.json :subscribed_events
      t.references :connected_by, foreign_key: { to_table: :users }
      t.datetime :connected_at, null: false
      t.references :paused_by, foreign_key: { to_table: :users }
      t.datetime :paused_at
      t.references :disconnected_by, foreign_key: { to_table: :users }
      t.datetime :disconnected_at
      t.datetime :last_success_at
      t.datetime :first_failed_at
      t.string :last_error
      t.datetime :sync_started_at
      t.datetime :last_pass_started_at
      t.timestamps
      t.index %i[entity_id status]
      t.index %i[status provider]
      t.index %i[owner_type owner_id]
    end

    create_table :integration_sync_runs do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :kind, limit: 20, null: false
      t.string :trigger, limit: 20, null: false
      t.string :event_name, limit: 60
      t.string :subject_type, limit: 40
      t.bigint :subject_id
      t.string :status, limit: 20, null: false, default: "queued"
      t.json :payload
      t.integer :attempts, null: false, default: 0
      t.integer :read_count, null: false, default: 0
      t.integer :written_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.string :error_message
      t.text :error_detail
      t.string :job_id, limit: 64
      t.references :created_by, foreign_key: { to_table: :users }
      t.datetime :queued_at, null: false
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
      t.index %i[integration_connection_id id], name: "idx_integration_sync_runs_on_connection_and_id"
      t.index %i[status queued_at]
      t.index %i[subject_type subject_id]
    end

    create_table :integration_record_links do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :local_type, limit: 40, null: false
      t.bigint :local_id, null: false
      t.string :external_type, limit: 60, null: false
      t.string :external_id, null: false
      t.string :origin, limit: 10, null: false
      t.string :fingerprint, limit: 64
      t.datetime :last_synced_at
      t.timestamps
      t.index %i[integration_connection_id local_type local_id external_type], unique: true,
                                                                               name: "idx_integration_links_on_local"
      t.index %i[integration_connection_id external_type external_id], unique: true,
                                                                       name: "idx_integration_links_on_external"
    end
  end
end
