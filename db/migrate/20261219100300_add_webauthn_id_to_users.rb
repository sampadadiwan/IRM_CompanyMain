# The random handle a user's passkeys are registered under (WebAuthn user.id); set on the first registration.
class AddWebauthnIdToUsers < ActiveRecord::Migration[8.1]
  def change
    change_table :users, bulk: true do |t|
      t.string :webauthn_id, limit: 64
      t.index :webauthn_id, unique: true
    end
  end
end
