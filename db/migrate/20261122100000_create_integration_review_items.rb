# salesforce-connector D4: records pulled from another system, waiting for a person to accept or dismiss
class CreateIntegrationReviewItems < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_review_items do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :external_type, limit: 40, null: false
      t.string :external_id, limit: 64, null: false
      t.string :status, limit: 10, null: false, default: "pending"
      t.json :fields, null: false
      t.string :fingerprint, limit: 64
      t.boolean :changed_since_accept, null: false, default: false
      t.string :record_type, limit: 40
      t.bigint :record_id
      t.references :reviewed_by, foreign_key: { to_table: :users }
      t.datetime :reviewed_at
      t.timestamps
    end
    add_index :integration_review_items, %i[integration_connection_id external_type external_id], unique: true, name: "idx_integration_review_items_on_external"
    add_index :integration_review_items, %i[integration_connection_id status id], name: "idx_integration_review_items_on_status"
    add_index :integration_review_items, %i[record_type record_id]
  end
end
