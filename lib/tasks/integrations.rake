# slack-capture post-deploy: fill integration_connections.inbound_account_key from each connection's
# grant (Slack: settings["team_id"]). Dry run by default; EXECUTE=1 writes.
#   bin/rails integrations:backfill_inbound_account_key
#   EXECUTE=1 bin/rails integrations:backfill_inbound_account_key
namespace :integrations do
  desc "Backfill inbound_account_key on integration connections (dry run unless EXECUTE=1)"
  task backfill_inbound_account_key: :environment do
    execute = ENV["EXECUTE"] == "1"
    changed = 0
    IntegrationConnection.where(inbound_account_key: nil).not_disconnected.find_each do |connection|
      key = connection.settings_hash["team_id"].presence
      next unless key

      puts "#{execute ? 'Set' : 'Would set'} connection #{connection.id} (#{connection.name}) → #{key}"
      connection.update_columns(inbound_account_key: key) if execute
      changed += 1
    end
    puts "#{changed} connection(s) #{execute ? 'updated' : 'to update'}#{' — run with EXECUTE=1 to write' unless execute}"
  end
end
