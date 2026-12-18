# frozen_string_literal: true

# Endpoints of the passkey sudo window (docs/security/passkey_sudo_window.md). The prompt's Stimulus controller asks for
# `options` (a fresh one-use challenge), signs it with the person's passkey, and posts the answer to `create`, which opens
# the 10-minute window. `destroy` is the header pill's "End now".
class PasskeySudoController < ApplicationController
  # A refusal (Login-as) answers JSON, because the callers are fetch() calls, not page loads
  rescue_from Pundit::NotAuthorizedError do
    render json: { error: "Signed in as another user: ask them to do this. It can't be confirmed on their behalf." }, status: :forbidden
  end

  # GET /passkey_sudo/options - a fresh random challenge, kept in the session with its time and used once by #create
  def options
    authorize :passkey_sudo, :options?
    return render(json: { error: "Add a passkey first." }, status: :unprocessable_content) unless current_user.webauthn_credentials.exists?

    challenge = SecureRandom.random_bytes(32)
    session[PasskeySudo::CHALLENGE_KEY] = { "challenge" => Base64.strict_encode64(challenge), "at" => Time.current.to_i }
    render json: PasskeyAssertion.options(user: current_user, challenge_bytes: challenge)
  end

  # POST /passkey_sudo - verify the signed challenge; on success open the window
  def create
    authorize :passkey_sudo, :create?
    stored = session.delete(PasskeySudo::CHALLENGE_KEY) || {} # deleted first: a challenge is good for one attempt only
    fresh = stored["challenge"].present? && stored["at"].to_i > PasskeySudo::CHALLENGE_TTL.ago.to_i
    return render(json: { error: "That took too long. Try again." }, status: :unprocessable_content) unless fresh

    result = PasskeyAssertion.verify(user: current_user, challenge_bytes: Base64.strict_decode64(stored["challenge"]), response: params[:assertion])
    return render(json: { error: result.message }, status: :unprocessable_content) unless result.ok?

    # Keep the credential bookkeeping (sign count, last used) explicit on the writing role, as other session-time writes do
    ActiveRecord::Base.connected_to(role: :writing) { result.credential.used!(result.sign_count) }
    PasskeySudo.open!(session, current_user, result.credential)
    SecurityEvents.record("passkey.sudo_started", user: current_user, details: { nickname: result.credential.nickname })
    render json: { ok: true, until_epoch: session[PasskeySudo::UNTIL_KEY] }
  end

  # DELETE /passkey_sudo - "End now"
  def destroy
    authorize :passkey_sudo, :destroy?
    # Which passkey opened the window, read before close! forgets it, so the trail names it like passkey.sudo_started does
    nickname = current_user.webauthn_credentials.find_by(id: session[PasskeySudo::CREDENTIAL_KEY])&.nickname
    PasskeySudo.close!(session)
    SecurityEvents.record("passkey.sudo_ended", user: current_user, details: { nickname: }.compact)
    redirect_back_or_to root_path, status: :see_other
  end
end
