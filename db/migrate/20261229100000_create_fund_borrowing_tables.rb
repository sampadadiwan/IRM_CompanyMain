# Phase 6 tables of openspec/changes/debt-fund-management (design.md, card ⑧): what the fund itself owes. New, empty tables;
# nothing existing changes.
class CreateFundBorrowingTables < ActiveRecord::Migration[8.1]
  def change
    # A credit line the fund can draw on, and its limit
    create_table :fund_facilities do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.string :lender_name, limit: 100, null: false
      t.string :currency, limit: 5, null: false
      t.decimal :limit_cents, precision: 20, scale: 2, null: false, default: 0
      # For information: interest is entered when it is paid, never worked out
      t.decimal :rate_pct, precision: 9, scale: 6
      # The last day money can be drawn
      t.date :ends_on
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end

    # One draw. repaid_cents, interest_cents and repaid_on are added up from its repayments (FundBorrowingRecorder)
    create_table :fund_borrowings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: false
      t.references :fund_facility, null: false, foreign_key: true, index: false
      t.date :drawn_on, null: false
      t.date :due_on
      t.date :repaid_on
      t.decimal :amount_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :repaid_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :interest_cents, precision: 20, scale: 2, null: false, default: 0
      t.string :client_token, limit: 36, null: false
      t.references :user, null: false, foreign_key: true
      t.datetime :reversed_at
      t.string :reversal_reason, limit: 500
      t.references :reversed_by, foreign_key: { to_table: :users }
      t.timestamps
      t.index %i[fund_id repaid_on]
      t.index %i[fund_facility_id client_token], unique: true
    end

    create_table :fund_borrowing_repayments do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund_borrowing, null: false, foreign_key: true, index: false
      t.date :paid_on, null: false
      t.decimal :amount_cents, precision: 20, scale: 2, null: false, default: 0
      t.decimal :interest_cents, precision: 20, scale: 2, null: false, default: 0
      t.string :client_token, limit: 36, null: false
      t.references :user, null: false, foreign_key: true
      t.datetime :reversed_at
      t.string :reversal_reason, limit: 500
      t.references :reversed_by, foreign_key: { to_table: :users }
      t.timestamps
      t.index %i[fund_borrowing_id client_token], unique: true, name: "idx_fund_borrowing_repayments_token"
    end
  end
end
