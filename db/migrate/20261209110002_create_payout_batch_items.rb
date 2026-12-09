# distribution-payout-files D9 — each payment as it was written into a payout file; survives payment deletion
# (no FK to the payment), keeps only the account's last 4 (design card ⑥; lld "Schema Detail").
class CreatePayoutBatchItems < ActiveRecord::Migration[8.1]
  def change
    create_table :payout_batch_items do |t|
      t.bigint :payout_batch_id, null: false
      # Hold check: a payment in an open batch is left out of the next file (H18)
      t.bigint :capital_distribution_payment_id, null: false
      t.bigint :investor_kyc_id
      t.string :investor_name, null: false
      t.string :routing_number, limit: 20
      t.string :account_last4, limit: 4
      t.decimal :amount_cents, precision: 20, scale: 2, null: false
      # PPD | CCD for NACHA; null for bank templates
      t.string :sec_code, limit: 3
      t.datetime :created_at, null: false
      t.index :payout_batch_id
      t.index :capital_distribution_payment_id
    end
  end
end
