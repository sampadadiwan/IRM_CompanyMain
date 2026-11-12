# Fund ledger (derived) — splits (openspec/changes/fund-ledger-derived, business-rules.md section 7, H30–H33).
# A split moves part of one line a recipe writes (e.g. a distribution's "other deductions" in Fee payable) into an
# account the fund picks (Carry payable), by a fee's name, a number custom field or a choice custom field's value.
#
#   part        which recipe line is split: call_other_fees | distribution_gross | distribution_tax |
#               distribution_deductions | purchase_bank | sale_bank (FundLedgerSplit::PARTS)
#   basis       how the amount is found: fee (a call / distribution fee, by name) | amount (a number custom field) |
#               category (a choice custom field: records with this value move whole)
#   name        the fee's name, or the custom field's name (as stored on the record)
#   value       the choice to match (category only)
#   financial_statement_account_id  the fund account the amount moves to
# One row per (fund, part, basis, name, value); no foreign keys, as for the other ledger tables.
class CreateFundLedgerSplits < ActiveRecord::Migration[8.1]
  def change
    create_table :fund_ledger_splits do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.string :part, limit: 30, null: false
      t.string :basis, limit: 20, null: false
      t.string :name, limit: 100, null: false
      t.string :value, limit: 100
      t.bigint :financial_statement_account_id, null: false
      t.timestamps
      t.index :entity_id
      t.index :financial_statement_account_id, name: "idx_fl_splits_on_account"
      t.index %i[fund_id part basis name value], unique: true, name: "idx_fl_splits_unique"
    end
  end
end
