# US investor residency, tax id, eligibility declarations and tax forms
# (openspec/changes/us-spv-investor-onboarding, lld.md#schema-detail).
# Additive only: nullable columns on investor_kycs (no backfill) and three new tables.
class AddUsInvestorEligibility < ActiveRecord::Migration[8.1]
  def change
    change_table :investor_kycs, bulk: true do |t|
      t.string :country_code, limit: 2
      t.string :us_state_code, limit: 2
      # SSN / EIN, encrypted by InvestorKyc, so the column holds ciphertext (hence no short limit)
      t.string :tax_id
      # Deterministic encryption: the import and duplicate checks look a tax id up exactly
      t.index %i[entity_id tax_id]
    end

    create_table :investor_eligibility_declarations do |t|
      t.bigint :entity_id, null: false
      t.bigint :investor_id, null: false
      t.bigint :investor_kyc_id, null: false
      t.string :accredited_basis, limit: 40, null: false
      t.string :qp_basis, limit: 40
      t.boolean :benefit_plan, null: false, default: false
      t.boolean :borrowed_to_invest, null: false, default: false
      t.boolean :disqualifying_event, null: false, default: false
      t.integer :look_through_count, null: false, default: 1
      t.boolean :excluded_from_headcount, null: false, default: false
      t.boolean :gp_affiliate, null: false, default: false
      t.string :status, limit: 20, null: false, default: "pending_review"
      t.string :review_note, limit: 500
      t.bigint :declared_by_id, null: false
      t.datetime :declared_at, null: false
      t.bigint :reviewed_by_id
      t.datetime :reviewed_at
      t.date :valid_until
      t.datetime :expiry_alerted_at
      # The evidence / signed form is a document of the record itself (WithFolder)
      t.bigint :document_folder_id
      t.timestamps
      t.index %i[investor_kyc_id id], name: "idx_eligibility_declarations_on_kyc_and_id"
      t.index %i[entity_id status], name: "idx_eligibility_declarations_on_entity_and_status"
      t.index :investor_id
      t.index :valid_until
      t.index :document_folder_id
    end

    create_table :investor_tax_forms do |t|
      t.bigint :entity_id, null: false
      t.bigint :investor_id, null: false
      t.bigint :investor_kyc_id, null: false
      t.string :form_kind, limit: 10, null: false
      t.string :tin_type, limit: 10, null: false
      t.date :signed_on, null: false
      t.date :expires_on
      t.string :treaty_country, limit: 2
      t.string :fatca_status, limit: 60
      t.bigint :created_by_id, null: false
      t.datetime :expiry_alerted_at
      # The evidence / signed form is a document of the record itself (WithFolder)
      t.bigint :document_folder_id
      t.timestamps
      t.index %i[investor_kyc_id id]
      t.index :entity_id
      t.index :investor_id
      t.index :expires_on
      t.index :document_folder_id
    end

    create_table :spv_limit_alerts do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.string :kind, limit: 20, null: false
      t.string :level, limit: 20, null: false
      t.timestamps
      t.index :entity_id
      t.index %i[fund_id kind level], unique: true
    end
  end
end
