# Slack's v0 request signing for capture scenarios (slack-capture LLD Test Plumbing)
module SlackInboundSigning
  SECRET = "test-signing-secret".freeze

  module_function

  def sign(body, timestamp, secret: SECRET)
    "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "v0:#{timestamp}:#{body}")}"
  end
end
