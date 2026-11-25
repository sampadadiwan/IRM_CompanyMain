# Connect links in bulk (openspec/changes/integration-portfolio-scale § 2): when the founder first opened the link, so
# the fund can chase the ones who opened it but didn't connect.
class AddOpenedAtToIntegrationConnectLinks < ActiveRecord::Migration[8.1]
  def change
    add_column :integration_connect_links, :opened_at, :datetime
  end
end
