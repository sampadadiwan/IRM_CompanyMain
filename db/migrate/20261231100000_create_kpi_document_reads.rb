# Which KPI report documents the KPI Report Analyst has read, so a file is read once and never noted twice.
# A new, empty table: no existing row changes.
class CreateKpiDocumentReads < ActiveRecord::Migration[8.1]
  def change
    create_table :kpi_document_reads do |t|
      t.references :entity, null: false
      # One row per document: a replaced file updates it
      t.references :document, null: false, index: { unique: true }
      # The stored file's id, which changes when the file is replaced
      t.string :file_key, limit: 500, null: false
      t.integer :notes_count, null: false, default: 0
      t.timestamps
    end
  end
end
