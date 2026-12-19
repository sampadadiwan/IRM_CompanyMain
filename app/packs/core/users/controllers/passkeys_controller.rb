# frozen_string_literal: true

# My profile › Passkeys (add-jarvis-outbox card ⑥, H214, H215, X220, X222, X232, X233). A user lists, adds and removes only their
# own passkeys, never while signed in as another user. The browser does the ceremony (passkey_controller.js); the server verifies
# it (PasskeyRegistration) and keeps the public key.
class PasskeysController < ApplicationController
  CHALLENGE_SESSION_KEY = :passkey_registration

  # X233 — another person's passkey id is simply not found
  rescue_from ActiveRecord::RecordNotFound do
    render plain: "Not found", status: :not_found
  end

  def index
    authorize WebauthnCredential
    @passkeys = policy_scope(WebauthnCredential).order(:created_at)
    @user = current_user
    @two_factor_on = current_user.two_factor_mode.present?
  end

  # JSON creation options. The challenge stays in the session for 5 minutes (#create reads it back, once).
  def new
    authorize WebauthnCredential
    # Opened in the browser (a typed or linked URL) this is the Passkeys page, not raw options (owner, 2026-12-18: a link here
    # showed JSON). The page's "Add a passkey" fetches this as JSON.
    return redirect_to(passkeys_path) unless request.format.json?

    options, challenge = PasskeyRegistration.options(user: current_user)
    session[CHALLENGE_SESSION_KEY] = { "challenge" => challenge, "at" => Time.current.to_i }
    render json: options
  end

  def create
    authorize WebauthnCredential
    stored = session.delete(CHALLENGE_SESSION_KEY) || {}
    fresh = stored["at"].to_i > PasskeyRegistration::CHALLENGE_TTL.ago.to_i
    result = PasskeyRegistration.create(user: current_user, nickname: params[:nickname], response: params[:credential],
                                        challenge: (stored["challenge"] if fresh))
    if result.ok?
      redirect_to passkeys_path, notice: "Passkey added."
    else
      redirect_to passkeys_path, alert: result.message
    end
  end

  def destroy
    passkey = policy_scope(WebauthnCredential).find(params[:id])
    authorize passkey
    passkey.destroy!
    SecurityEvents.record("passkey.removed", user: current_user, details: { nickname: passkey.nickname })
    UserMailer.with(entity_id: current_user.entity_id, user_id: current_user.id, nickname: passkey.nickname, change: "removed")
              .passkey_changed.deliver_later
    redirect_to passkeys_path, notice: "Passkey removed."
  end

  private

  # WebauthnCredentialPolicy refuses Login-as with its own sentence (X222) rather than the generic 403 page
  def deny_access(exception = nil)
    return super if current_user.support_user_id.blank?

    redirect_to passkeys_path, alert: "Passkeys can't be changed while signed in as another user.", status: :see_other
  end
end
