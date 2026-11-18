# Scenario Studio: a fund scenario is the fund's actual ledger as of a date plus an ordered list of
# assumptions (revalue, exit, follow-on, write-off, distribute), run through one engine so base and
# scenario numbers come from the same code on the same date. Lives alongside the older
# PortfolioScenario / Summary Scenario screens, which are untouched.
class CreateFundScenarios < ActiveRecord::Migration[8.1]
  def change
    create_table :fund_scenarios do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :name, limit: 100, null: false
      t.text :description
      t.date :as_of_date, null: false
      # draft | published
      t.string :status, limit: 20, null: false, default: "draft"
      t.datetime :published_at
      # inputs_digest of the result that was published, so the screen can say "changed since publish"
      t.string :published_digest, limit: 64
      # Last sensitivity grid: { assumption_id, metric, rows, cols, values, computed_at }
      t.json :sensitivity
      t.timestamps
    end

    create_table :fund_scenario_assumptions do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.references :fund_scenario, null: false, foreign_key: true
      # revalue | exit | follow_on | write_off | distribute
      t.string :kind, limit: 20, null: false
      t.integer :position, null: false, default: 0
      t.boolean :enabled, null: false, default: true
      t.bigint :portfolio_company_id
      t.bigint :investment_instrument_id
      t.date :effective_date, null: false
      t.json :params
      t.text :notes
      t.timestamps
    end
    add_index :fund_scenario_assumptions, :portfolio_company_id

    create_table :fund_scenario_results do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.references :fund_scenario, null: false, foreign_key: true
      # SHA-256 of the scenario's inputs; a result is current only while this matches the scenario
      t.string :inputs_digest, limit: 64, null: false
      t.integer :engine_version, null: false, default: 1
      # queued | running | ok | failed
      t.string :status, limit: 20, null: false, default: "queued"
      t.text :error_message
      t.date :horizon_date
      t.json :base_metrics
      t.json :scenario_metrics
      t.json :steps
      t.json :warnings
      t.datetime :computed_at
      t.timestamps
    end
    add_index :fund_scenario_results, %i[fund_scenario_id inputs_digest]
  end
end
