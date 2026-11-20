# The one-time `state` value that ties a return from the other system's sign-in page to the person
# who started it (design D4). It is signed, expires in 10 minutes, names the user, entity, connector
# and (for a reconnect) the connection, and is single-use: its nonce lives in the session and is
# deleted on the first return. Worked examples E2 (expired), E3 (replayed), E4 (someone else's).
module IntegrationOauthState
  class Invalid < StandardError; end

  PURPOSE = :integration_oauth
  EXPIRES_IN = 10.minutes
  SESSION_KEY = :integration_oauth_nonce

  module_function

  def issue(session:, user:, provider_key:, connection: nil)
    nonce = SecureRandom.urlsafe_base64(24)
    session[SESSION_KEY] = nonce
    verifier.generate({ "n" => nonce, "u" => user.id, "e" => user.entity_id, "p" => provider_key,
                        "c" => connection&.id }, expires_in: EXPIRES_IN, purpose: PURPOSE)
  end

  # @return [Hash] { provider_key:, entity_id:, connection_id: }
  # @raise [Invalid] bad signature, expired, replayed, or started by someone else
  def consume(session:, token:, user:)
    expected_nonce = session.delete(SESSION_KEY)
    data = verifier.verified(token.to_s, purpose: PURPOSE)
    raise Invalid, "unverifiable or expired" unless data.is_a?(Hash)
    raise Invalid, "replayed" unless expected_nonce.present? && ActiveSupport::SecurityUtils.secure_compare(expected_nonce, data["n"].to_s)
    raise Invalid, "not this user" unless data["u"] == user.id && data["e"] == user.entity_id

    { provider_key: data["p"], entity_id: data["e"], connection_id: data["c"] }
  end

  def verifier
    Rails.application.message_verifier(PURPOSE)
  end
end
