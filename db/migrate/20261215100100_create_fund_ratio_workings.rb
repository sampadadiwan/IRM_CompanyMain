# FP-G1 / D-FP1: the working behind each stored fund ratio lives in its own table, not on fund_ratios
# (FundRatio is audited on every column and is read with SELECT *). New table, so no INSTANT question.
class CreateFundRatioWorkings < ActiveRecord::Migration[8.1]
  def change
    create_table :fund_ratio_workings do |t|
      t.bigint :fund_ratio_id, null: false
      t.json :working, null: false
      t.string :inputs_fingerprint, limit: 64
      t.integer :version, limit: 2, null: false, default: 1 # smallint
      t.timestamps
    end

    add_index :fund_ratio_workings, :fund_ratio_id, unique: true
    add_foreign_key :fund_ratio_workings, :fund_ratios, on_delete: :cascade
  end
end
