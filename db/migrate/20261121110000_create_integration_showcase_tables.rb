# Integration showcase (openspec/changes/integration-showcase): a firm's prepared demo data, and runs
# of the scripted scenarios on the Simulators page.
class CreateIntegrationShowcaseTables < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_showcases do |t|
      t.references :entity, null: false, foreign_key: true, index: { unique: true }
      t.string :status, limit: 10, null: false, default: "preparing"
      t.json :data, null: false
      t.string :error_message
      t.references :prepared_by, foreign_key: { to_table: :users }
      t.timestamps
    end

    create_table :integration_showcase_runs do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.string :scenario_key, limit: 60, null: false
      t.string :status, limit: 10, null: false, default: "ready"
      t.integer :current_step, null: false, default: 0
      t.json :context, null: false
      t.json :step_results, null: false
      t.references :started_by, foreign_key: { to_table: :users }
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
      t.index %i[entity_id scenario_key id], name: "idx_showcase_runs_on_scenario"
    end
  end
end
