# distribution-payout-files D8, D10, D12 — one row per payout file download; holds its payments while open
# (design card ⑥; lld "Schema Detail").
class CreatePayoutBatches < ActiveRecord::Migration[8.1]
  def change
    create_table :payout_batches do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.bigint :capital_distribution_id, null: false
      # Batch #n, numbered per distribution from 1
      t.integer :number, null: false
      t.string :kind, limit: 20, null: false
      # open | cancelled — "closed" is derived (D10)
      t.string :status, limit: 20, null: false, default: "open"
      t.date :effective_date, null: false
      t.integer :payments_count, null: false, default: 0
      t.decimal :total_cents, precision: 20, scale: 2, null: false, default: 0
      t.string :currency, limit: 3, null: false
      # The exact file as downloaded (Shrine) — Download again returns it byte for byte (D12)
      t.text :file_data, null: false
      t.string :file_name, null: false
      # audits.version of the payout format that wrote it
      t.integer :format_version
      t.bigint :created_by_id, null: false
      t.bigint :cancelled_by_id
      t.datetime :cancelled_at
      t.string :cancel_reason, limit: 500
      # Send-once claim for the "payout file downloaded" alert (E76)
      t.datetime :approvers_notified_at
      t.timestamps
      # E62 — backstop against two downloads taking the same number
      t.index %i[capital_distribution_id number], unique: true
      t.index :entity_id
      t.index :fund_id
    end
  end
end
