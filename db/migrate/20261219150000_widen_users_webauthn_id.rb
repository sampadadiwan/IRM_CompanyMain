# WebAuthn.generate_user_id is 64 random bytes, base64url-encoded: 86 characters. The column was 64, so MySQL refused it on the
# first passkey set-up ("Data too long for column 'webauthn_id'", owner on dev, 2026-12-18); the test database (sqlite) ignores
# varchar limits, which is how it got through. 128 leaves room and keeps the unique index small.
class WidenUsersWebauthnId < ActiveRecord::Migration[8.1]
  def up
    change_column :users, :webauthn_id, :string, limit: 128
  end

  def down
    change_column :users, :webauthn_id, :string, limit: 64
  end
end
