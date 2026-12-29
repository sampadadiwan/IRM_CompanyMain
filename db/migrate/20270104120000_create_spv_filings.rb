# US SPV filings (openspec/changes/us-spv-filings, lld.md#schema-detail): one nullable column on funds (no backfill,
# existing funds are untouched) and five new tables.
class CreateSpvFilings < ActiveRecord::Migration[8.1]
  def change
    # The confirmed day the filing clock starts; blank = not sold or not confirmed
    add_column :funds, :first_sale_date, :date

    create_table :spv_offerings do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.string :cik, limit: 10
      t.bigint :offering_amount_cents
      t.date :closed_on
      t.string :first_sale_source, limit: 10
      t.string :first_sale_reason, limit: 500
      t.bigint :first_sale_document_id
      t.bigint :first_sale_confirmed_by_id
      t.datetime :first_sale_confirmed_at
      t.date :proposed_first_sale_date
      t.bigint :proposed_document_id
      t.json :rejected_document_ids
      t.date :first_sale_alerted_on
      t.timestamps
      t.index :entity_id
      t.index :fund_id, unique: true
    end

    create_table :spv_sales do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.bigint :capital_commitment_id, null: false
      t.date :sold_on, null: false
      t.string :country_code, limit: 2
      t.string :us_state_code, limit: 2
      t.timestamps
      t.index :entity_id
      t.index :capital_commitment_id, unique: true
      t.index %i[fund_id us_state_code]
    end

    create_table :spv_filings do |t|
      t.bigint :entity_id, null: false
      t.bigint :fund_id, null: false
      t.string :kind, limit: 20, null: false
      # "" for SEC filings, never null, so the unique key collides
      t.string :state, limit: 2, null: false, default: ""
      t.integer :sequence, null: false, default: 1
      t.date :triggered_on
      t.date :due_on
      t.boolean :due_assumed, null: false, default: false
      t.boolean :provisional, null: false, default: false
      t.bigint :rule_id
      t.string :status, limit: 15, null: false, default: "open"
      t.date :filed_on
      t.string :filed_by, limit: 10
      t.string :accession_number, limit: 20
      t.bigint :evidenced_by_id
      t.datetime :checked_at
      t.string :not_required_reason
      t.boolean :not_required_manual, null: false, default: false
      t.date :reminded_on
      t.date :overdue_notified_on
      t.bigint :document_folder_id
      t.datetime :deleted_at
      t.timestamps
      t.index %i[fund_id kind state sequence], unique: true
      t.index %i[entity_id status due_on]
      t.index :rule_id
      t.index :deleted_at
    end

    create_table :spv_filing_checks do |t|
      t.bigint :entity_id, null: false
      t.bigint :spv_filing_id, null: false
      t.string :outcome, limit: 10, null: false
      t.string :accession_number, limit: 20, null: false
      t.json :results, null: false
      t.datetime :created_at, null: false
      t.index :entity_id
      t.index %i[spv_filing_id created_at]
    end

    create_table :us_state_filing_rules do |t|
      # Blank = the CapHive default
      t.bigint :entity_id
      t.string :state, limit: 2, null: false
      # Blank = not known whether the state asks for a notice
      t.boolean :required
      t.integer :days_after_sale, null: false, default: 15
      t.integer :renewal_months
      t.bigint :fee_cents
      t.string :fee_note
      t.string :late_fee_note
      t.string :renewal_fee_note
      t.string :filing_method
      t.string :deadline_confidence, limit: 6
      t.string :fee_confidence, limit: 6
      t.string :note, limit: 500
      t.string :source_url, limit: 500
      t.date :checked_on
      t.date :legal_reviewed_on
      t.date :effective_from, null: false
      t.bigint :created_by_id
      t.timestamps
      t.index %i[state entity_id effective_from], name: "idx_us_state_filing_rules_lookup"
    end
  end
end
