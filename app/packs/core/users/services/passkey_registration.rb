# frozen_string_literal: true

# Adds a passkey to a user's account (add-jarvis-outbox card ⑥; lld.md > Error Mapping). Two steps, both in the browser's
# ceremony: #options hands the browser what to ask the authenticator, #create verifies what came back and stores the public key.
#
# Attestation "none": we do not restrict authenticator vendors (design FAQ). User verification is REQUIRED - a passkey that
# cannot prove the person is present AND verified (fingerprint, face, PIN) is refused, otherwise a stolen unlocked laptop's
# key could approve messages (X220).
class PasskeyRegistration
  CHALLENGE_TTL = 5.minutes

  Result = Struct.new(:credential, :message, keyword_init: true) do
    def ok? = credential.present?
  end

  class << self
    # @return [Hash] PublicKeyCredentialCreationOptions as JSON-ready hash; the challenge is returned separately to be kept in the session
    def options(user:)
      # GET requests are read-only (DatabaseSelector), so the one-time id is written through the writing role
      ActiveRecord::Base.connected_to(role: :writing) { user.update_column(:webauthn_id, WebAuthn.generate_user_id) } if user.webauthn_id.blank?
      opts = WebAuthn::Credential.options_for_create(
        user: { id: user.webauthn_id, name: user.email, display_name: user.full_name },
        exclude: user.webauthn_credentials.pluck(:external_id),
        authenticator_selection: { user_verification: "required", resident_key: "preferred" },
        attestation: "none"
      )
      [opts.as_json, opts.challenge]
    end

    # @param challenge [String] the one #options issued, kept in the session
    # @param response [String] the browser's credential, as JSON text
    # @return [Result]
    def create(user:, nickname:, response:, challenge:)
      return Result.new(message: "This passkey request expired. Try again.") if challenge.blank?

      credential = WebAuthn::Credential.from_create(JSON.parse(response.to_s))
      credential.verify(challenge, user_verification: true)
      record = user.webauthn_credentials.new(external_id: credential.id, public_key: credential.public_key,
                                             sign_count: credential.sign_count, nickname: nickname.to_s.strip)
      return Result.new(message: record.errors.map(&:message).to_sentence) unless record.save

      SecurityEvents.record("passkey.added", user:, details: { nickname: record.nickname })
      UserMailer.with(entity_id: user.entity_id, user_id: user.id, nickname: record.nickname, change: "added").passkey_changed.deliver_later
      Result.new(credential: record)
    rescue WebAuthn::UserVerifiedVerificationError
      Result.new(message: "This device couldn't verify you. Try another passkey.")
    rescue WebAuthn::Error, JSON::ParserError, ArgumentError => e
      Rails.logger.warn("[passkey] registration refused user_id=#{user.id}: #{e.class}")
      Result.new(message: "This passkey couldn't be added. Try again.")
    end
  end
end
