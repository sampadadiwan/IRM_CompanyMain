# distribution-payout-files D1, D3 — a fund's one payout file format (NACHA or a mapped bank template) and its
# second-person confirmation state (design card ①②; lld "Schema Detail").
class CreatePayoutFileFormats < ActiveRecord::Migration[8.1]
  def change
    create_table :payout_file_formats do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      # nacha | bank_template
      t.string :kind, limit: 20, null: false
      # awaiting | active — any saved change waits for a second approver (D3)
      t.string :status, limit: 20, null: false, default: "awaiting"
      # NACHA originator details; limits are the NACHA field widths
      t.string :bank_routing_number, limit: 9
      t.string :bank_name, limit: 23
      t.string :company_id, limit: 10
      t.string :company_name, limit: 16
      t.string :entry_description, limit: 10, default: "DISTRIB"
      # "ifsc_code" or "field:<KYC custom field name>" (D4)
      t.string :routing_source, limit: 100
      # { "<firm account type>" => "checking" | "savings" | "none" }
      t.json :account_type_map
      t.boolean :offset_debit, null: false, default: false
      # encrypted (ciphertext needs room beyond the 17-character plain value)
      t.string :offset_account_number
      # Bank template: stored sample file (Shrine), the header row and each column's filling (D2)
      t.text :template_data
      t.integer :header_row, null: false, default: 1
      t.json :column_mappings
      # Maker and confirmer (D3)
      t.bigint :changed_by_id
      t.datetime :changed_at
      t.bigint :confirmed_by_id
      t.datetime :confirmed_at
      t.boolean :only_approver, null: false, default: false
      # Send-once claim for the "needs a second approver" alert (E22)
      t.datetime :approvers_notified_at
      t.timestamps
      t.index :fund_id, unique: true
      t.index :entity_id
    end
  end
end
