# frozen_string_literal: true

# Passkeys (add-jarvis-outbox, D30; lld.md > Configuration). The relying-party id and the one allowed origin come from BASE_URL
# (one per region: IN, US) and NEVER from the request host, so a forged Host header cannot make a foreign page's assertion verify.
# Dev and test fall back to the same default their .env files use.
require "webauthn"

base_url = ENV.fetch("BASE_URL", "http://localhost:3000").to_s.strip
WebAuthn.configure do |config|
  config.allowed_origins = [base_url.sub(%r{/+\z}, "")]
  config.rp_id = URI.parse(base_url).host
  config.rp_name = "CapHive"
end
