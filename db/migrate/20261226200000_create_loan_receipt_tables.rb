# Phase 2 tables of openspec/changes/debt-fund-management (lld.md › Schema Detail): money received on loans, how each
# receipt was split over the payments due, and one row per firm and day for the daily run. New, empty tables, and one column on loan_draws.
class CreateLoanReceiptTables < ActiveRecord::Migration[8.1]
  def change
    # Why a draw was corrected, kept in History with the old values (H32)
    add_column :loan_draws, :correction_reason, :string, limit: 500

    create_table :loan_receipts do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan, null: false, foreign_key: true, index: false
      # received — cash from the borrower; applied — money already on account, used later; reversal — undoes another row
      t.string :kind, limit: 10, null: false, default: "received"
      t.date :received_on, null: false
      t.decimal :cash_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :tax_cents, precision: 20, scale: 2, null: false, default: 0
      # What was left after the matches: repaid early, or put on account (negative when an applied row uses it)
      t.decimal :early_principal_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :on_account_cents, precision: 20, scale: 2, null: false, default: 0
      t.string :excess_use, limit: 10
      # Loan currency to fund currency on the day, for the income row (H25)
      t.decimal :exchange_rate, precision: 20, scale: 8
      t.string :reference, limit: 100
      t.string :client_token, limit: 36, null: false
      t.references :reversal_of, foreign_key: { to_table: :loan_receipts }, index: { unique: true }
      t.string :reversal_reason, limit: 500
      t.datetime :reversed_at
      # Cleared when the row it points to is removed by a reversal
      t.references :portfolio_cashflow, foreign_key: { on_delete: :nullify }
      t.references :portfolio_investment, foreign_key: { on_delete: :nullify }
      t.references :user, null: false, foreign_key: true
      t.timestamps
      t.index %i[loan_id received_on]
      t.index %i[loan_id client_token], unique: true
      t.index %i[entity_id reference]
    end

    create_table :loan_receipt_matches do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :loan_receipt, null: false, foreign_key: true
      t.references :loan_due, null: false, foreign_key: true
      t.decimal :fee_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :interest_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :principal_cents, precision: 20, scale: 2, null: false, default: 0
      t.timestamps
    end

    create_table :loan_daily_runs do |t|
      t.references :entity, null: false, foreign_key: true, index: false
      t.date :run_on, null: false
      t.datetime :finished_at
      t.datetime :summary_sent_at
      t.json :failed_loan_ids
      t.timestamps
      t.index %i[entity_id run_on], unique: true
    end
  end
end
