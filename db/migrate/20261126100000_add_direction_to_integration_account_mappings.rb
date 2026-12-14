# xero-fund-ledger-sync D4 — which side is the record for a mapped account: "in" (from the other system)
# or "out" (to it). Null for KPI mappings and for accounts not mapped.
class AddDirectionToIntegrationAccountMappings < ActiveRecord::Migration[8.1]
  def change
    add_column :integration_account_mappings, :direction, :string, limit: 3
  end
end
