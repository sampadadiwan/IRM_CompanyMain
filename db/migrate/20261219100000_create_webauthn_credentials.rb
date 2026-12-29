# Passkeys (openspec/changes/add-jarvis-outbox, lld.md > Schema Detail): one row per authenticator a user registered. Only the
# PUBLIC key is stored; a removed passkey is deleted (the security event keeps the trail).
class CreateWebauthnCredentials < ActiveRecord::Migration[8.1]
  def change
    create_table :webauthn_credentials do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, limit: 255, null: false
      t.text :public_key, null: false
      t.bigint :sign_count, null: false, default: 0
      t.string :nickname, limit: 60, null: false
      t.datetime :last_used_at
      t.timestamps
      t.index :external_id, unique: true
    end
  end
end
