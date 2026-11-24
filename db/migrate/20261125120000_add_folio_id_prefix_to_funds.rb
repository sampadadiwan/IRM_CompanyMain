# Auto-assigned folio IDs (Fund features: auto_folio_id). The prefix new folio IDs start with,
# e.g. "F-" gives F-0001, F-0002… Nullable add, so MySQL 8 applies it instantly.
class AddFolioIdPrefixToFunds < ActiveRecord::Migration[8.1]
  def change
    add_column :funds, :folio_id_prefix, :string, limit: 10
  end
end
