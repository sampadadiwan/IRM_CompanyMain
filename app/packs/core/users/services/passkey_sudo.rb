# frozen_string_literal: true

# The "sudo window" (docs/security/passkey_sudo_window.md): after one passkey check, approvals and deletes stop asking for
# 10 minutes. State lives only in the (encrypted cookie) session, so signing out (session reset) ends it. The window is NOT
# extended by activity: the point is a short, fixed exposure for a hijacked browser.
class PasskeySudo
  WINDOW = 10.minutes
  CHALLENGE_TTL = 2.minutes
  UNTIL_KEY = "passkey_sudo_until"
  USER_KEY = "passkey_sudo_user_id"
  CREDENTIAL_KEY = "passkey_sudo_credential_id"
  STARTED_KEY = "passkey_sudo_started_at"
  CHALLENGE_KEY = "passkey_sudo_challenge"

  class << self
    # Is a window open for THIS user? The stored user id must match so a session reused by another sign-in never inherits
    # it; Login-as (support_user_id) can never have one, because the passkey belongs to the client user.
    def open?(session, user)
      return false if user.nil? || user.support_user_id.present?

      session[UNTIL_KEY].to_i > Time.current.to_i && session[USER_KEY] == user.id
    end

    # Starts the window now (called only after PasskeyAssertion.verify succeeded)
    def open!(session, user, credential)
      session[UNTIL_KEY] = WINDOW.from_now.to_i
      session[STARTED_KEY] = Time.current.to_i
      session[USER_KEY] = user.id
      session[CREDENTIAL_KEY] = credential.id
    end

    # "End now" button: forget the window at once
    def close!(session)
      [UNTIL_KEY, STARTED_KEY, USER_KEY, CREDENTIAL_KEY].each { |key| session.delete(key) }
    end

    # Whole seconds until the window closes (0 when closed), for the header countdown
    def seconds_left(session)
      [session[UNTIL_KEY].to_i - Time.current.to_i, 0].max
    end

    # When the window closes / opened, as times for display
    def until_time(session) = Time.zone.at(session[UNTIL_KEY].to_i)

    def started_time(session) = Time.zone.at(session[STARTED_KEY].to_i)
  end
end
