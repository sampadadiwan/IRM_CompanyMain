# plaid-bank-feed D4 — the fund's posted money-in bank transactions read through Plaid (design ⑤), kept so each
# feed reconciliation run sees the whole call window, not only the newest read.
class CreateBankFeedDeposits < ActiveRecord::Migration[8.1]
  def change
    create_table :bank_feed_deposits do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.bigint :integration_connection_id, null: false
      # Plaid's transaction_id — one row per transaction per bank login (idempotent re-reads, E14)
      t.string :transaction_id, limit: 100, null: false
      t.string :account_id, limit: 100
      t.string :account_mask, limit: 10
      t.date :date, null: false
      # Money in, positive, in the fund's currency (Plaid's amount is negative for money in)
      t.decimal :amount_cents, precision: 20, scale: 2, null: false
      t.string :currency, limit: 5
      t.string :description, limit: 1000
      t.string :counterparty_name
      # E22 — the bank withdrew a deposit already recorded as a payment
      t.datetime :withdrawn_at
      t.timestamps
    end
    add_index :bank_feed_deposits, %i[integration_connection_id transaction_id], unique: true, name: "idx_bank_feed_deposits_conn_txn"
    add_index :bank_feed_deposits, %i[fund_id date]
    add_index :bank_feed_deposits, :entity_id
  end
end
