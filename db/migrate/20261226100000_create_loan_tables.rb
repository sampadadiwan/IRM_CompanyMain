# Phase 1 tables of openspec/changes/debt-fund-management (lld.md › Schema Detail): loans, their agreed terms,
# what was lent, what is owed, and dated benchmark rates. New, empty tables only; no existing table changes.
class CreateLoanTables < ActiveRecord::Migration[8.1]
  def change
    create_table :loans do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: false
      t.references :investment_instrument, null: false, foreign_key: true
      t.references :portfolio_company, null: false, foreign_key: { to_table: :investors }
      # One loan per holding; empty until the first draw makes the holding
      t.references :aggregate_portfolio_investment, foreign_key: true, index: { unique: true }
      t.string :name, limit: 100, null: false
      t.string :borrower_name, limit: 100, null: false
      t.string :currency, limit: 5, null: false
      # "fund-instrument" while the loan exists, empty once deleted (MySQL has no partial indexes)
      t.string :live_key, limit: 45
      t.string :status, limit: 15, null: false, default: "draft"
      t.decimal :commitment_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :outstanding_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :overdue_cents, precision: 20, scale: 2, null: false, default: 0
      t.date :oldest_unpaid_on
      t.date :next_due_on
      t.decimal :next_due_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :accrued_interest_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :on_account_cents, precision: 20, scale: 2, null: false, default: 0
      t.references :document_folder, foreign_key: { to_table: :folders }
      t.date :non_accrual_from
      t.datetime :position_at
      t.boolean :partly_modelled, null: false, default: false
      t.datetime :deleted_at, index: true
      t.timestamps
      t.index :live_key, unique: true
      t.index %i[fund_id status]
      t.index %i[fund_id oldest_unpaid_on]
      t.index %i[fund_id next_due_on]
    end

    create_table :loan_terms_versions do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :investment_instrument, null: false, foreign_key: true, index: false
      t.integer :version_no, null: false, default: 1
      t.string :status, limit: 12, null: false, default: "draft"
      t.date :effective_from
      t.integer :schema_version, null: false, default: 1
      t.json :terms, null: false
      t.json :schedule_snapshot
      t.references :source_document, foreign_key: { to_table: :documents }
      t.string :source_reference, limit: 250
      t.string :schedule_source, limit: 10, null: false, default: "built"
      t.date :maturity_on, index: true
      t.string :rate_type, limit: 10
      t.string :rating, limit: 20
      t.string :seniority, limit: 20
      t.string :security_note, limit: 250
      t.datetime :submitted_at
      t.datetime :approved_at
      t.references :approved_by, foreign_key: { to_table: :users }
      t.string :rejection_reason, limit: 500
      t.timestamps
      t.index %i[investment_instrument_id version_no], unique: true, name: "idx_loan_terms_version_no"
      t.index %i[investment_instrument_id status], name: "idx_loan_terms_status"
    end

    create_table :loan_draws do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan, null: false, foreign_key: true, index: false
      t.date :drawn_on, null: false
      t.decimal :amount_cents, precision: 20, scale: 2, null: false, default: 0
      # The form's token: a double click saves one draw
      t.string :client_token, limit: 36, null: false
      t.references :portfolio_investment, foreign_key: true, index: { unique: true }
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[loan_id drawn_on]
      t.index %i[loan_id client_token], unique: true
    end

    create_table :loan_dues do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan, null: false, foreign_key: true, index: false
      t.references :fund, null: false, foreign_key: true, index: false
      t.string :kind, limit: 10, null: false, default: "scheduled"
      t.string :charge_type, limit: 20
      t.string :charge_reason, limit: 500
      t.string :cancel_reason, limit: 500
      t.date :charged_from
      t.date :charged_to
      t.string :client_token, limit: 36
      t.references :user, foreign_key: true
      t.references :loan_terms_version, foreign_key: true
      t.date :period_from, null: false
      t.date :due_on, null: false
      t.date :original_on, null: false
      t.decimal :interest_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :principal_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :fee_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :pik_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :original_total_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :settled_cents, precision: 20, scale: 2, null: false, default: 0
      t.string :state, limit: 20, null: false, default: "open"
      t.date :settled_on
      t.boolean :estimated, null: false, default: false
      t.timestamps
      t.index %i[loan_id due_on]
      t.index %i[fund_id state due_on]
      t.index %i[loan_id client_token], unique: true
    end

    create_table :benchmark_rates do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.string :benchmark, limit: 20, null: false
      t.date :rate_on, null: false
      t.decimal :rate_pct, precision: 9, scale: 6, null: false
      t.timestamps
      t.index %i[entity_id benchmark rate_on], unique: true
    end
  end
end
