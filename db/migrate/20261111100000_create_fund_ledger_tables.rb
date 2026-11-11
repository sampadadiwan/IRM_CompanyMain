# Fund ledger (derived) — openspec/changes/fund-ledger-derived, design "Data model and schema changes", LLD "Schema Detail".
#
# Five additive tables for the optional per-fund ledger, plus one nullable column on financial_statements.
# Nothing here touches account_entries: the ledger only reads existing records and stores what a person decides
# (settings, roles, per-account rules) and what has no record anywhere else (manual journals).
class CreateFundLedgerTables < ActiveRecord::Migration[8.1]
  def change
    # ① The per-fund switch and the few choices the recipes need (one row per fund)
    create_table :fund_ledger_settings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: { unique: true }
      # Ledger mode: false = statements only (today's behaviour)
      t.boolean :enabled, null: false, default: false
      # First day of a financial year; every ledger figure is measured from the day before (D4, D5)
      t.date :go_live_date
      # Fees called with capital: "capital" (part of investors' capital) or "manager" (collected for the manager)
      t.string :drawdown_fee_treatment, limit: 10, null: false, default: "capital"
      # The account entry whose latest value is the real bank balance, for the cash check (D10)
      t.string :bank_statement_entry_type, limit: 60
      t.string :bank_statement_entry_name, limit: 125
      t.timestamps
    end

    # ① Which of the fund's statement accounts plays each fixed role (Bank, Contributions, …)
    create_table :fund_ledger_roles do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true, index: false
      t.string :role, limit: 30, null: false
      t.references :financial_statement_account, null: false, foreign_key: true, index: { name: "idx_fl_roles_on_account" }
      t.timestamps
    end
    add_index :fund_ledger_roles, %i[fund_id role], unique: true

    # ① Per-account ledger settings, kept off the FS accounts table (D15)
    create_table :fund_ledger_account_settings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.references :financial_statement_account, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true, name: "idx_fl_account_settings_on_account" }
      # The asset or liability account that takes this income/expense account's other leg
      t.bigint :settles_against_account_id
      # Optional AIF pass-through label on income and gain accounts
      t.string :tax_type, limit: 20
      t.timestamps
    end
    add_index :fund_ledger_account_settings, :settles_against_account_id, name: "idx_fl_account_settings_on_settles_against"
    add_foreign_key :fund_ledger_account_settings, :financial_statement_accounts, column: :settles_against_account_id

    # ④ Manual journals: opening balance, payments, adjustments, reversals
    create_table :fund_ledger_journals do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.string :kind, limit: 12, null: false, default: "payment"
      t.date :journal_date, null: false
      t.string :description, limit: 250, null: false
      # draft → submitted → approved
      t.string :status, limit: 10, null: false, default: "draft"
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :approved_at
      t.text :rejection_reason
      t.references :reversal_of, foreign_key: { to_table: :fund_ledger_journals }
      # WithFolder: attachments
      t.references :document_folder, foreign_key: { to_table: :folders }
      # "opening-<fund_id>" for the opening balance, else NULL: at most one opening per fund
      t.string :opening_key, limit: 30
      t.timestamps
      t.index :opening_key, unique: true
      t.index %i[fund_id status journal_date], name: "idx_fl_journals_on_fund_status_date"
    end

    # ④ One line per account
    create_table :fund_ledger_journal_lines do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :fund, null: false, foreign_key: true
      t.references :fund_ledger_journal, null: false, foreign_key: { on_delete: :cascade }
      t.references :financial_statement_account, null: false, foreign_key: true, index: { name: "idx_fl_journal_lines_on_account" }
      # Natural sign (as the statements show the account)
      t.decimal :amount_cents, precision: 20, scale: 2, null: false, default: 0
      t.timestamps
    end

    # ⑦ Reason given when locking while the cash check warns (D11)
    add_column :financial_statements, :lock_reason, :text
  end
end
