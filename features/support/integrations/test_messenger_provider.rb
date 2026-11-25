# A stand-in capture connector, defined only for Cucumber (slack-capture D10): proves the capture
# foundation without Slack. Requests are JSON signed with a test secret; replies are the CaptureReply
# as JSON. Sender emails come from a canned map, and lookups are counted (H5).
class TestMessengerProvider < IntegrationProvider
  SECRET = "test-messenger-secret".freeze
  cattr_accessor :emails, default: {}
  cattr_accessor :lookups, default: 0
  cattr_accessor :forms, default: []

  def key = "test_messenger"
  def label = "Test messenger"
  def capabilities = []
  def configured? = true
  def capture? = true
  def inbound_account_key(grant) = grant.settings["workspace"]
  def capture_ready?(connection) = Array(connection.settings_hash["granted_scopes"]).include?("capture")
  def help_text = "Test messenger help"
  def usage_text = "Use: note <investor>: <text>"

  def self.sign(body, timestamp) = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "#{timestamp}:#{body}")

  def verify_inbound!(request)
    timestamp = request.headers["X-Test-Timestamp"].to_s
    raise InboundInvalid, "stale" unless timestamp.match?(/\A\d+\z/) && (Time.current.to_i - timestamp.to_i).abs <= 300
    raise InboundInvalid, "signature" unless ActiveSupport::SecurityUtils.secure_compare(self.class.sign(request.raw_post, timestamp),
                                                                                         request.headers["X-Test-Signature"].to_s)

    false
  end

  def parse_inbound(request, simulated:)
    body = JSON.parse(request.raw_post)
    attrs = { text: body["text"], on: (Date.iso8601(body["on"]) if body["on"]) }.compact
    InboundRequest.build(provider_key: key, account_key: body["workspace"].to_s, simulated:, external_user_id: body["user"].to_s,
                         action: body.fetch("action", "save").to_sym, kind: body.fetch("kind", "note"), query: body["query"],
                         owner_id: body["owner_id"], owner_name: body["owner_name"], attrs:, source: body["source"],
                         context: body.slice("place", "poster", "permalink"), raw: {})
  end

  def render(reply, _inbound)
    [200, { type: reply.type, message: reply.message, status: reply.status, options: reply.options, record_id: reply.record&.id }]
  end

  def lookup_user_email(_connection, external_user_id)
    self.class.lookups += 1
    self.class.emails[external_user_id]
  end

  def open_form(_connection, _inbound, defaults)
    self.class.forms << defaults
    true
  end
end
