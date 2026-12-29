# Jarvis briefing ("what changed since my last session") counts a firm's new documents and names the five newest:
# `WHERE entity_id = ? AND created_at >= ?`. documents is one of the largest tables, so the index is its own migration and is
# built online on MySQL (ALGORITHM=INPLACE, LOCK=NONE: reads and writes continue during the build), the same way
# AddReportCoveringIndexToAccountEntries does it. SQLite (the test database) has no such clauses and just builds the index.
# openspec/changes/add-jarvis-console (design D17, R9; lld.md > Schema Detail).
class AddEntityCreatedAtIndexToDocuments < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEX_NAME = "index_documents_on_entity_id_and_created_at".freeze

  def up
    return if index_name_exists?(:documents, INDEX_NAME)

    if connection.adapter_name.match?(/mysql/i)
      # One statement, so the ALGORITHM / LOCK clauses apply (add_index cannot pass LOCK through)
      execute("ALTER TABLE documents ADD INDEX #{INDEX_NAME} (entity_id, created_at), ALGORITHM=INPLACE, LOCK=NONE")
    else
      add_index :documents, %i[entity_id created_at], name: INDEX_NAME
    end
  end

  def down
    remove_index :documents, name: INDEX_NAME if index_name_exists?(:documents, INDEX_NAME)
  end
end
