Rails.application.config.session_store :cookie_store,
                                       key: '_caphive_session',
                                       domain: :all,
                                       tld_length: 2,
                                       expire_after: 6.hours, # idle timeout: cookie expiry slides forward on every request
                                       secure: !Rails.env.local?,
                                       httponly: true

# Background requests that never change the session (CSP reports, the ActionCable handshake, assets) must not
# write it back: with a sliding expiry every response re-sends the cookie, and a stale copy finishing after a
# redirect overwrites the newer session (lost flash, undone logout). lib/middleware/session_write_skip.rb
require_relative "../../lib/middleware/session_write_skip"
Rails.application.config.middleware.insert_after ActionDispatch::Session::CookieStore, SessionWriteSkip
