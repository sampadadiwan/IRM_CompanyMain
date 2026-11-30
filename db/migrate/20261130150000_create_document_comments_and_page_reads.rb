# Document viewer: fund-side review comments and per-page reading records.
# openspec/changes/pdf-viewer-enhancements/design.md#data-model-and-schema-changes
class CreateDocumentCommentsAndPageReads < ActiveRecord::Migration[8.1]
  def change
    # One row per WebViewer annotation (highlight, note or reply) - D6
    create_table :document_comments do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :document, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      # WebViewer's annotation Id, and the Id of the comment a reply answers
      t.string :annotation_id, limit: 64, null: false
      t.string :in_reply_to, limit: 64
      t.integer :page_number, null: false
      # The cleaned single-annotation XFDF the viewer imports (DocumentCommentXfdf)
      t.text :xfdf, null: false
      t.timestamps
      t.index %i[document_id annotation_id], unique: true
      t.index %i[document_id in_reply_to]
    end

    # One running total of seconds per reader per page - D10
    create_table :document_page_reads do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :document, null: false, foreign_key: true, index: false
      # "u<user id>" or "s<doc share id>"; user_id / doc_share_id are kept for names, without a
      # foreign key so the history survives a removed user or share link (E28)
      t.string :reader_key, limit: 24, null: false
      t.bigint :user_id
      t.bigint :doc_share_id
      t.integer :page_number, null: false
      t.integer :seconds, null: false, default: 0
      # The page count the viewer last reported, for "9 of 12" (D13)
      t.integer :page_count, null: false
      t.datetime :last_read_at, null: false
      t.timestamps
      t.index %i[document_id reader_key page_number], unique: true, name: "index_document_page_reads_on_doc_reader_page"
      t.index %i[document_id last_read_at]
      t.index :user_id
      t.index :doc_share_id
    end
  end
end
