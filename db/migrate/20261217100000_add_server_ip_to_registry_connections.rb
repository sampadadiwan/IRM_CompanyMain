# Each fund's CKYC and direct KRA requests leave through the fund's own server, recorded here. Until now every
# fund used the one server named by CKYC_EGRESS_PROXY, so existing connections are given that one: without the fill
# their lookups would stop at this deploy (openspec/changes/archive/2026-12-24-ckyc-server-per-client, design D4).
class AddServerIpToRegistryConnections < ActiveRecord::Migration[8.1]
  TABLES = %i[ckyc_connections kra_connections].freeze

  def up
    TABLES.each { |table| add_column table, :server_ip, :string, limit: 45 }
    fill_server_ips
  end

  def down
    TABLES.each { |table| remove_column table, :server_ip }
  end

  # E4: only rows with no server yet, and no other column, so a tested connection stays tested
  def fill_server_ips
    proxy = ENV["CKYC_EGRESS_PROXY"].presence
    return say("CKYC_EGRESS_PROXY is not set: no connections to fill") unless proxy

    ip = connection.quote(URI.parse(proxy).host)
    TABLES.each { |table| connection.update("UPDATE #{table} SET server_ip = #{ip} WHERE server_ip IS NULL") }
  end
end
