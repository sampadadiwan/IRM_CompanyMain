require "jwt"

# Checks a Plaid webhook's signature (openspec/changes/plaid-bank-feed, design ③, D3; Plaid's "Webhook verification"):
#   1. the Plaid-Verification header is a JWT signed ES256 (any other algorithm is refused before any key is fetched)
#   2. its key (by kid) comes from Plaid's webhook_verification_key/get, through the connection's own HTTP — so a
#      simulated connection's key comes from the mock — and is cached for a day
#   3. the signature verifies, iat is at most 5 minutes old (X8 — replay), and request_body_sha256 equals the body's
#      SHA-256 (X7 — a changed body)
# Returns true or false; never raises for a bad message (X6).
class PlaidWebhookVerifier
  MAX_AGE = 5.minutes
  KEY_CACHE = 1.day

  def initialize(connection, provider: IntegrationProviders.fetch("plaid"))
    @connection = connection
    @provider = provider
  end

  def valid?(header, body)
    return false if header.blank? || header.length > 4096

    # 1. Read the unverified header first: ES256 only, and a kid to look up
    _payload, head = JWT.decode(header, nil, false)
    return false unless head["alg"] == "ES256" && head["kid"].present?

    # 2. Plaid's key for that kid; 3. signature, age and body hash
    key = public_key(head["kid"].to_s.first(100))
    return false unless key

    payload, = JWT.decode(header, key, true, algorithm: "ES256")
    fresh?(payload["iat"]) && ActiveSupport::SecurityUtils.secure_compare(payload["request_body_sha256"].to_s, Digest::SHA256.hexdigest(body.to_s))
  rescue JWT::DecodeError, IntegrationProvider::Error, OpenSSL::PKey::PKeyError, JSON::ParserError, ArgumentError
    false
  end

  private

  def fresh?(iat)
    iat.is_a?(Integer) && Time.zone.at(iat) >= MAX_AGE.ago && Time.zone.at(iat) <= 1.minute.from_now
  end

  # A key Plaid says is expired is refused; the cache is per kid and per simulated/real (the mock's key is per process)
  def public_key(kid)
    jwk = Rails.cache.fetch(["plaid-webhook-key", @connection.simulated? ? "sim" : "live", kid], expires_in: KEY_CACHE) do
      @provider.client(@connection).webhook_verification_key_get(kid)["key"]
    end
    return nil if jwk.blank? || jwk["expired_at"].present?

    JWT::JWK.import(jwk.slice("kty", "crv", "x", "y", "kid")).verify_key
  end
end
