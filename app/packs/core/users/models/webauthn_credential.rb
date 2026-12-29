# frozen_string_literal: true

# One passkey of a user (add-jarvis-outbox, design card ⑥): the public half only. The private key never leaves the person's
# device, so nothing here is a secret - but the values are still kept out of logs (filter_parameter_logging).
#
# sign_count is the authenticator's use counter: a response whose counter goes backwards means a cloned authenticator and is
# refused (X219). Many platform authenticators always send 0; the gem only enforces the counter when it is non-zero.
class WebauthnCredential < ApplicationRecord
  MAX_PER_USER = 10

  belongs_to :user

  validates :external_id, :public_key, presence: true
  validates :external_id, uniqueness: { message: "This passkey is already added." }
  validates :nickname, presence: true, length: { maximum: 60 }
  validate :under_the_limit, on: :create

  def used!(sign_count)
    update!(sign_count:, last_used_at: Time.current)
  end

  private

  def under_the_limit
    errors.add(:base, "You can have up to #{MAX_PER_USER} passkeys. Remove one first.") if user && user.webauthn_credentials.count >= MAX_PER_USER
  end
end
