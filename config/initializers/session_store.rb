Rails.application.config.session_store :cookie_store,
                                       key: '_caphive_session',
                                       domain: :all,
                                       tld_length: 2,
                                       expire_after: 6.hours, # idle timeout: cookie expiry slides forward on every request
                                       secure: !Rails.env.local?,
                                       httponly: true
