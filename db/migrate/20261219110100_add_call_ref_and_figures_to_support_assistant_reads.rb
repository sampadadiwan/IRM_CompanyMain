# Jarvis slow brain (lld.md > Schema Detail): a citable call reference and the cited values on a read. Its own migration: the
# reads table is large, so this is an online ALTER outside a DDL transaction.
class AddCallRefAndFiguresToSupportAssistantReads < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :support_assistant_reads, :call_ref, :string, limit: 8
    add_column :support_assistant_reads, :figures, :json
    add_index :support_assistant_reads, %i[request_id call_ref]
  end
end
