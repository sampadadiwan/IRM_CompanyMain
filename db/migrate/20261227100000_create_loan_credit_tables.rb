# Phase 4 tables of openspec/changes/debt-fund-management (design.md, card ⑤): the promises a borrower made, their
# results, what was decided about a loan, and each fund's loan settings. New, empty tables, and one column on loans
# (our own table, not yet in use anywhere).
class CreateLoanCreditTables < ActiveRecord::Migration[8.1]
  def change
    # How the loan is doing. `status` stays the lifecycle: draft, submitted, approved, active, closed
    add_column :loans, :credit_status, :string, limit: 15, null: false, default: "performing"

    # One row per fund; a fund without a row uses these defaults
    create_table :loan_settings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: { unique: true }
      t.integer :non_accrual_days, null: false, default: 90
      t.string :close_frequency, limit: 10, null: false, default: "quarterly"
      t.timestamps
    end

    create_table :loan_covenants do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.references :loan, null: false, foreign_key: true
      t.string :name, limit: 100, null: false
      t.string :plain_words, limit: 250
      # figure, document or confirmation
      t.string :kind, limit: 12, null: false, default: "figure"
      t.string :compare, limit: 10
      t.decimal :limit_value, precision: 20, scale: 4
      t.decimal :warning_value, precision: 20, scale: 4
      t.string :unit, limit: 10
      # [{ from, limit, warning }]: limits that change from a date
      t.json :limit_steps
      t.string :frequency, limit: 12, null: false
      # Empty for a promise tested once, after its test
      t.date :next_test_on
      t.string :kpi_name, limit: 100
      t.string :kpi_period, limit: 12
      t.integer :cure_days
      # Stops testing and keeps the results
      t.date :ended_on
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[entity_id next_test_on]
    end

    create_table :loan_covenant_tests do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan_covenant, null: false, foreign_key: true, index: false
      t.date :test_on, null: false
      # The result that counts. Empty (not false) on a corrected one, so any number of them can share a date
      t.boolean :current, default: true # rubocop:disable Rails/ThreeStateBooleanColumn
      t.decimal :value, precision: 20, scale: 4
      t.decimal :limit_used, precision: 20, scale: 4
      t.decimal :warning_used, precision: 20, scale: 4
      t.string :result, limit: 10, null: false
      t.date :fix_by
      t.date :waived_until
      t.string :note, limit: 500
      # The evidence. Never stops a document or report from being deleted
      t.references :document, foreign_key: { on_delete: :nullify }
      t.references :kpi_report, foreign_key: { on_delete: :nullify }
      # Empty when CapHive marked it missing
      t.references :user, foreign_key: true
      t.timestamps
      t.index %i[loan_covenant_id test_on current], unique: true, name: "idx_loan_covenant_tests_counting"
    end

    create_table :loan_credit_decisions do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.references :loan, null: false, foreign_key: true, index: false
      # One open suggestion or request per loan and kind (per result for a waiver); empty once decided
      t.string :open_key, limit: 45
      t.string :kind, limit: 15, null: false
      t.string :status, limit: 10, null: false, default: "suggested"
      t.date :effective_on, null: false
      t.date :until_on
      t.decimal :amount_cents, precision: 20, scale: 2
      t.decimal :before_cents, precision: 20, scale: 2
      t.decimal :principal_cents, precision: 20, scale: 2
      t.decimal :recovery_pct, precision: 5, scale: 2
      t.string :reason, limit: 1000
      # What a suggestion is about, so one that was dismissed doesn't come back the next morning
      t.string :cause, limit: 60
      t.string :decision_note, limit: 500
      t.references :loan_covenant_test, foreign_key: true
      # What it made
      t.references :valuation, foreign_key: { on_delete: :nullify }
      t.references :portfolio_investment, foreign_key: { on_delete: :nullify }
      t.references :requested_by, foreign_key: { to_table: :users }
      t.references :decided_by, foreign_key: { to_table: :users }
      t.datetime :requested_at
      t.datetime :decided_at
      t.timestamps
      t.index :open_key, unique: true
      t.index %i[loan_id kind status]
      t.index %i[entity_id status]
    end
  end
end
