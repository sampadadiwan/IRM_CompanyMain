# CKYC 1.0 lookups go straight to CERSAI (openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3): a connection holds the fund's
# signing key, the last CERSAI request number and the day ops were last alerted, and no longer needs the Digio
# service's address and login.
class AddCersaiDirectToCkycConnections < ActiveRecord::Migration[8.1]
  def up
    change_table :ckyc_connections, bulk: true do |t|
      t.text :signing_private_key
      t.integer :request_number, null: false, default: 0
      t.date :setup_alerted_on
    end
    change_column_null :ckyc_connections, :service_url, true
    change_column_null :ckyc_connections, :api_client_id, true
  end

  def down
    if select_value("SELECT 1 FROM ckyc_connections WHERE service_url IS NULL OR api_client_id IS NULL LIMIT 1")
      raise ActiveRecord::IrreversibleMigration,
            "Some CKYC connections have no service URL or API login. Fill them in or delete those connections first."
    end

    change_column_null :ckyc_connections, :api_client_id, false
    change_column_null :ckyc_connections, :service_url, false
    change_table :ckyc_connections, bulk: true do |t|
      t.remove :signing_private_key, :request_number, :setup_alerted_on
    end
  end
end
