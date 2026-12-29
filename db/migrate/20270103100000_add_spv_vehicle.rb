# US SPV vehicle and templates (openspec/changes/us-spv-vehicle-and-conversion, lld.md#schema-detail).
# Two nullable columns on funds (no backfill, so existing funds are untouched) and two new tables.
class AddSpvVehicle < ActiveRecord::Migration[8.1]
  def change
    # nil for every existing fund: "is this an SPV, and in which market?"
    change_table :funds, bulk: true do |t|
      t.string :vehicle_type, limit: 10
      t.string :market, limit: 2
      t.index %i[entity_id vehicle_type]
    end

    create_table :spv_settings do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.bigint :spv_template_id
      t.string :target_company, limit: 100
      t.string :structure, limit: 20, null: false, default: "llc"
      t.string :formation_state, limit: 2, default: "DE"
      # Encrypted at rest (SpvSetting), so the column holds ciphertext
      t.string :ein
      t.string :exemption, limit: 6, null: false, default: "506b"
      t.string :ic_exemption, limit: 4, null: false, default: "3c1"
      t.integer :max_investors, default: 100
      t.string :default_unit_type, limit: 40, null: false, default: "Member"
      t.string :fund_close_name, limit: 40, null: false, default: "First Close"
      t.timestamps
      t.index :entity_id
      t.index :fund_id, unique: true
    end

    create_table :spv_templates do |t|
      t.bigint :entity_id, null: false
      t.string :name, limit: 100, null: false
      t.string :market, limit: 2, default: "us"
      t.string :structure, limit: 20, null: false, default: "llc"
      t.string :formation_state, limit: 2, default: "DE"
      t.string :exemption, limit: 6, null: false, default: "506b"
      t.string :ic_exemption, limit: 4, null: false, default: "3c1"
      t.integer :max_investors, default: 100
      t.string :default_unit_type, limit: 40, null: false, default: "Member"
      t.string :fund_close_name, limit: 40, null: false, default: "First Close"
      t.string :folio_id_prefix, limit: 10, default: "F-"
      t.decimal :management_fee, precision: 24, scale: 8, null: false, default: 0
      t.decimal :setup_fee, precision: 24, scale: 8, null: false, default: 0
      t.decimal :carry, precision: 24, scale: 8, null: false, default: 0
      t.bigint :source_fund_id
      t.boolean :archived, null: false, default: false
      t.timestamps
      t.index %i[entity_id name], unique: true
      t.index :source_fund_id
    end
  end
end
