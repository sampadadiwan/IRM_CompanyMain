# Single-use sign-in codes issued by the simulated consent page (design D4) and redeemed once by a
# mock token endpoint (worked examples H1, E15).
# - The code is self-contained: a signed, 10-minute message holding the entity, user, redirect_uri and
#   the choice made on the page (Rails.cache is a null store in test and optional in development, so
#   it can't hold them).
# - Single use is an atomic Redis SET NX on the code's nonce (Redis is already required by Sidekiq).
module IntegrationSimulatedConsent
  TTL = 10.minutes
  PURPOSE = :integration_simulated_consent

  module_function

  def issue!(provider_key:, entity_id:, user_id:, redirect_uri:, choice: {})
    verifier.generate({ "p" => provider_key, "e" => entity_id, "u" => user_id, "r" => redirect_uri,
                        "c" => choice, "n" => SecureRandom.hex(12) }, expires_in: TTL, purpose: PURPOSE)
  end

  # The payload the first time; nil if forged, expired, for another connector, or already used (E15)
  def redeem!(provider_key, code)
    data = verifier.verified(code.to_s, purpose: PURPOSE)
    return nil unless data.is_a?(Hash) && data["p"] == provider_key.to_s
    return nil unless first_use?(data["n"])

    { "entity_id" => data["e"], "user_id" => data["u"], "redirect_uri" => data["r"], "choice" => data["c"] || {} }
  end

  def first_use?(nonce)
    Sidekiq.redis { |redis| redis.call("SET", "integrations:simulated_consent:#{nonce}", "1", "NX", "EX", TTL.to_i) } == "OK"
  end

  def verifier
    Rails.application.message_verifier(PURPOSE)
  end
end
