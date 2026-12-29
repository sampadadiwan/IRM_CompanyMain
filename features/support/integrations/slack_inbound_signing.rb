# Slack's v0 request signing for capture scenarios (slack-capture LLD Test Plumbing). The secret is the firm's own
# Slack app's (slack-firm-owned-app); the capture steps pass it.
module SlackInboundSigning
  module_function

  def sign(body, timestamp, secret:)
    "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "v0:#{timestamp}:#{body}")}"
  end
end
