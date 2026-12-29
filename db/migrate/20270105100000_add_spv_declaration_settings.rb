# A US SPV's own declaration wording, checkboxes, validity and reuse (openspec/changes/us-spv-investor-onboarding,
# design card ⑧). Additive only, no backfill: NULL terms and a NULL wording mean CapHive's standard words.
class AddSpvDeclarationSettings < ActiveRecord::Migration[8.1]
  def change
    %i[spv_templates spv_settings].each do |table|
      change_table table, bulk: true do |t|
        # Statement, questions, choices with their meanings, and checkboxes (DeclarationWording)
        t.json :declaration_terms
        t.integer :declaration_valid_months, null: false, default: 12
        t.boolean :declaration_reuse, null: false, default: true
      end
    end

    change_table :investor_eligibility_declarations, bulk: true do |t|
      # The SPV it was given for; NULL when given before any commitment, and on earlier rows
      t.bigint :fund_id
      # Exactly what the investor read, and its fingerprint for "identical wording"
      t.json :wording
      t.string :wording_digest, limit: 64
      # Which of the offered choices was picked: two may share a meaning
      t.string :accredited_choice, limit: 50
      t.string :qp_choice, limit: 50
      # The months valid_until was worked out with
      t.integer :valid_months
      t.index :fund_id
    end

    create_table :spv_acknowledgements do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.bigint :investor_kyc_id, null: false
      t.text :text, null: false
      t.string :text_digest, limit: 64, null: false
      t.boolean :required, null: false
      t.boolean :agreed, null: false
      t.bigint :answered_by_id, null: false
      t.datetime :answered_at, null: false
      t.timestamps
      t.index :entity_id
      t.index :investor_kyc_id
      # One answer to one text; a "no" to a checkbox that later became required may be followed by a "yes"
      t.index %i[fund_id investor_kyc_id text_digest agreed], unique: true, name: "idx_spv_acknowledgements_once"
    end
  end
end
