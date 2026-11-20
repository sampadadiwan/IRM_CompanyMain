# Slack calling CapHive (integration-simulated-systems D10): form-encoded bodies signed exactly as
# Slack signs them — X-Slack-Request-Timestamp plus X-Slack-Signature = "v0=" + HMAC-SHA256 of
# "v0:<timestamp>:<body>" with the app's signing secret
# (https://api.slack.com/authentication/verifying-requests-from-slack). Simulated connections use the
# simulated app's signing secret. First used by slack-capture. Worked example H8.
class SlackMockCaller < IntegrationMockCaller
  SIGNING_SECRET = "simulated-signing-secret".freeze

  def self.sign(body, timestamp, secret: SIGNING_SECRET)
    "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "v0:#{timestamp}:#{body}")}"
  end

  # A Slack request with form params (slash commands; interactivity sends payload=<json>)
  def deliver_form(path:, params:, timestamp: Time.current.to_i)
    body = URI.encode_www_form(params)
    deliver(path:, body:, headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded",
                                     "HTTP_X_SLACK_REQUEST_TIMESTAMP" => timestamp.to_s,
                                     "HTTP_X_SLACK_SIGNATURE" => self.class.sign(body, timestamp) })
  end
end
