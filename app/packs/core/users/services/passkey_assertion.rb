# frozen_string_literal: true

# Checks a passkey assertion (add-jarvis-outbox card ⑥, D29, D30). The challenge is the approval's own (derived from its stored
# nonce and digest by AgentOutboxProposal), so a response signed for approval A cannot confirm approval B (X218). Every
# WebAuthn::Error maps to a named sentence; none leaks as a 500 (lld.md > Error Mapping).
class PasskeyAssertion
  Result = Struct.new(:credential, :sign_count, :message, keyword_init: true) do
    def ok? = credential.present?
  end

  MISMATCH = "This passkey response doesn't match this approval."
  UNVERIFIED = "This passkey couldn't be verified."

  class << self
    # @param challenge_bytes [String] 32 raw bytes
    def options(user:, challenge_bytes:)
      opts = WebAuthn::Credential.options_for_get(allow: user.webauthn_credentials.pluck(:external_id), user_verification: "required")
      opts.as_json.merge("challenge" => WebAuthn.configuration.encoder.encode(challenge_bytes))
    end

    # @param response [String] the browser's assertion as JSON text
    # @return [Result]
    def verify(user:, challenge_bytes:, response:)
      assertion = WebAuthn::Credential.from_get(JSON.parse(response.to_s))
      stored = user.webauthn_credentials.find_by(external_id: assertion.id)
      return Result.new(message: UNVERIFIED) if stored.nil?

      assertion.verify(WebAuthn.configuration.encoder.encode(challenge_bytes), public_key: stored.public_key,
                                                                               sign_count: stored.sign_count, user_verification: true)
      Result.new(credential: stored, sign_count: assertion.sign_count)
    rescue WebAuthn::ChallengeVerificationError
      Result.new(message: MISMATCH)
    rescue WebAuthn::Error, JSON::ParserError, ArgumentError => e
      Rails.logger.warn("[passkey] assertion refused user_id=#{user.id}: #{e.class}")
      Result.new(message: UNVERIFIED)
    end
  end
end
