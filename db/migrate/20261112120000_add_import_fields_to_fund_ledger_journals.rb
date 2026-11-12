# Fund ledger (derived) — journal import from Excel (openspec/changes/fund-ledger-derived, business-rules.md H26–H27,
# E71–E77, X26–X27).
#
#   import_ref        the Journal Ref of the upload's rows; unique per fund, so uploading the same file twice can't create
#                     the same journals twice (E75). Typed journals leave it empty (MySQL lets many NULLs share a unique
#                     index).
#   import_upload_id  the ImportUpload that made the journal: the journals list filters on it, the journal page links it.
#                     No foreign key, as for the other imported records (an upload can be deleted; its journals stay).
class AddImportFieldsToFundLedgerJournals < ActiveRecord::Migration[8.1]
  def change
    # One ALTER for both columns and both indexes
    change_table :fund_ledger_journals, bulk: true do |t|
      t.string :import_ref, limit: 40
      t.bigint :import_upload_id
      t.index :import_upload_id
      t.index %i[fund_id import_ref], unique: true
    end
  end
end
