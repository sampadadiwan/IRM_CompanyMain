# Each firm's own Slack app (openspec/changes/slack-firm-owned-app, design card ②): its keys, the
# capture address Slack's requests come to, the workspace fixed on first connect and the Saving check.
class CreateSlackApps < ActiveRecord::Migration[8.1]
  def change
    create_table :slack_apps, if_not_exists: true do |t|
      t.references :entity, null: false, foreign_key: true, index: { unique: true }
      t.string :inbound_token, limit: 40, null: false, index: { unique: true }
      t.string :client_id, limit: 40
      # Encrypted (Active Record encryption) - text, since ciphertext is longer than the value
      t.text :client_secret
      t.text :signing_secret
      t.string :team_id, limit: 20
      t.string :team_name
      t.references :saved_by, foreign_key: { to_table: :users }
      t.datetime :saved_at
      t.datetime :last_verified_at
      t.datetime :last_failed_at
      t.timestamps
    end
  end
end
