# frozen_string_literal: true

# A template's "Docs to append" list of KYC document names outgrew 255 characters (H1, E1).
# varchar(255) -> varchar(2000) keeps the same 2-byte length prefix under utf8mb4 (1020 -> 8000 bytes),
# so MySQL widens it in place without rebuilding documents; TEXT would copy the whole table.
# change_column restates the column's current default, null and collation, which keeps it in place.
class WidenDocumentsTemplateDocsToAppend < ActiveRecord::Migration[8.1]
  def up
    change_column :documents, :template_docs_to_append, :string, limit: 2000
  end

  # Shrinking rebuilds the table and fails once any list is longer than 255 characters
  def down
    change_column :documents, :template_docs_to_append, :string, limit: 255
  end
end
