# slack-capture D2: the workspace key an inbound request is routed by (Slack team id; room for a
# Teams tenant GUID later)
class AddInboundAccountKeyToIntegrationConnections < ActiveRecord::Migration[8.1]
  def change
    add_column :integration_connections, :inbound_account_key, :string, limit: 100
    add_index :integration_connections, %i[provider inbound_account_key], name: "idx_integration_connections_on_inbound_key"
  end
end
