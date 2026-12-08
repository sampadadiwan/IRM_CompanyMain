# Template Check results (openspec/changes/add-sablon-template-check, card ④): one append-only row per check
# of one template file, keyed by the Shrine file id so a replaced file reads as "not checked yet". Readers
# (the template card, generation, the Support Assistant) never re-parse the file. No updated_at
# (append-only) and no foreign keys, as support_assistant_reads: documents are soft-deleted and their
# rows go with them (Document has_many :template_checks, dependent: :delete_all).
class CreateTemplateChecks < ActiveRecord::Migration[8.1]
  def change
    create_table :template_checks do |t|
      t.bigint :entity_id, null: false
      t.bigint :document_id, null: false
      t.string :file_id, limit: 255, null: false
      t.string :status, limit: 12, null: false
      t.integer :problem_count, null: false, default: 0
      t.integer :stop_count, null: false, default: 0
      t.integer :auto_fixable_count, null: false, default: 0
      t.json :result
      t.string :source, limit: 12, null: false
      t.bigint :user_id
      t.bigint :before_fix_document_id
      t.string :fix_nonce, limit: 36
      t.datetime :created_at, null: false
      # Document#current_template_check: the newest row for the current file, in one indexed read
      t.index %i[document_id file_id created_at], name: "index_template_checks_on_doc_file_created"
      t.index :entity_id
      t.index :user_id
      t.index :before_fix_document_id
      # A fix preview reference applies once (design D9)
      t.index :fix_nonce, unique: true
    end

    # The fix preview counts documents generated from a template; documents.from_template_id had no
    # index. In-place on MySQL, so the large documents table is not locked.
    add_index :documents, :from_template_id, algorithm: :inplace
  end
end
