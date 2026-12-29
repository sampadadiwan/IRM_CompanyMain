# Phase 5 tables of openspec/changes/debt-fund-management (design.md, card ⑦): the closed periods of a fund's loans and
# each loan's figures in them. New, empty tables, and columns on our own loan tables only.
class CreateLoanPeriodCloses < ActiveRecord::Migration[8.1]
  def change
    create_table :loan_period_closes do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: false
      t.date :period_from, null: false
      t.date :period_to, null: false
      # One live close per fund and period; empty once it is reopened, so the period can be closed again
      t.string :open_key, limit: 40
      t.string :status, limit: 20, null: false, default: "draft"
      # Posted on approval, and its reversal when the period is reopened. Journals belong to the ledger
      t.references :fund_ledger_journal, foreign_key: { on_delete: :nullify }
      t.references :reversal_journal, foreign_key: { to_table: :fund_ledger_journals, on_delete: :nullify }
      t.references :submitted_by, foreign_key: { to_table: :users }
      t.datetime :submitted_at
      t.references :closed_by, foreign_key: { to_table: :users }
      t.datetime :closed_at
      t.string :rejection_reason, limit: 500
      t.references :reopen_requested_by, foreign_key: { to_table: :users }
      t.string :reopen_reason, limit: 500
      t.references :reopened_by, foreign_key: { to_table: :users }
      t.datetime :reopened_at
      t.timestamps
      t.index :open_key, unique: true
      t.index %i[fund_id period_to]
    end

    create_table :loan_period_figures do |t|
      t.references :loan_period_close, null: false, foreign_key: true, index: false
      t.references :loan, null: false, foreign_key: true
      # In the loan's currency
      %i[outstanding fell_due accrued accrued_before opening received income discount unpaid receivable].each do |name|
        t.decimal :"#{name}_cents", precision: 20, scale: 2, null: false, default: 0
      end
      # Empty until the loan has a value for the period
      t.decimal :value_cents, precision: 20, scale: 2
      # Typed with the close, so approving it also saves the price
      t.boolean :value_typed, null: false, default: false
      # Units of the fund's currency for one of the loan's, on the last day; and what the fund's value counts
      t.decimal :exchange_rate, precision: 20, scale: 8
      t.decimal :receivable_fund_cents, precision: 20, scale: 2, null: false, default: 0
      t.timestamps
      t.index %i[loan_period_close_id loan_id], unique: true, name: "idx_loan_period_figures_close_loan"
    end

    change_table :loan_receipts do |t|
      t.references :fund_ledger_journal, foreign_key: { on_delete: :nullify }
      # Discount and PIK already counted as income that this principal gave back (H68, E58)
      t.decimal :uplift_cents, precision: 20, scale: 2, null: false, default: 0
      # The distribution that paid this receipt's interest out to investors (H70)
      t.references :capital_distribution, foreign_key: { on_delete: :nullify }
    end

    # The ledger accounts loans post to, chosen or made the first time they are needed. Kept by id, so they can be renamed
    change_table :loan_settings do |t|
      t.bigint :interest_receivable_account_id
      t.bigint :interest_income_account_id
      t.bigint :tax_receivable_account_id
      t.bigint :on_account_account_id
    end
  end
end
