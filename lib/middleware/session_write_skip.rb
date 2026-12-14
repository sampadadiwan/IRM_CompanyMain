# frozen_string_literal: true

# Stops requests that never change the session from writing the session cookie back.
#
# The session cookie's expiry slides (config/initializers/session_store.rb: expire_after), so every response that
# carries the session re-sends the whole cookie. A browser fires many requests in the background - CSP violation
# reports, the ActionCable handshake, asset files - and when one of them started before a redirect and finishes
# after it, its response puts the *older* session back: the flash set by the redirect is lost, and a session
# change (a logout, a role switch) can be undone by a stale copy. Found by the CKYC browser features, where a
# lookup's "redirect with alert" intermittently showed no alert.
#
# These requests still read the session (ActionCable's connection identifies the user from it); they only skip
# the write. Placed inside the session middleware, so the session's options exist when it runs.
class SessionWriteSkip
  # path prefixes of requests that never change the session
  PATHS = %w[/cable /csp_reports /assets/].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env["PATH_INFO"].to_s
    if PATHS.any? { |prefix| path == prefix.chomp("/") || path.start_with?(prefix) }
      options = env[Rack::RACK_SESSION_OPTIONS]
      options[:skip] = true if options
    end
    @app.call(env)
  end
end
