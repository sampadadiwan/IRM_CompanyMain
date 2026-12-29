# The record of one "IO to SPV" and the rows it created (openspec/changes/us-spv-vehicle-and-conversion, D2).
class CreateSpvConversions < ActiveRecord::Migration[8.1]
  def change
    create_table :spv_conversions do |t|
      t.bigint :entity_id, null: false
      t.bigint :investment_opportunity_id, null: false
      # The IO id while pending or completed, else NULL: the unique index allows one live SPV per IO
      t.bigint :active_io_id
      t.bigint :fund_id
      t.bigint :spv_template_id, null: false
      t.bigint :user_id, null: false
      t.string :fund_name, null: false
      t.date :commitment_date, null: false
      t.string :status, limit: 10, null: false, default: "pending"
      t.string :error_message, limit: 500
      t.datetime :completed_at
      t.datetime :undone_at
      t.bigint :undone_by_id
      t.timestamps
      t.index :entity_id
      t.index :active_io_id, unique: true
      t.index :investment_opportunity_id
      t.index :fund_id
    end

    create_table :spv_conversion_lines do |t|
      t.bigint :entity_id, null: false
      t.bigint :spv_conversion_id, null: false
      t.bigint :expression_of_interest_id, null: false
      t.bigint :investor_id, null: false
      t.bigint :investor_kyc_id
      t.bigint :capital_commitment_id, null: false
      t.decimal :amount_cents, precision: 20, scale: 2, null: false, default: 0
      t.timestamps
      t.index :entity_id
      t.index %i[spv_conversion_id expression_of_interest_id], unique: true, name: "idx_spv_conversion_lines_unique_eoi"
    end
  end
end
