# Webhook endpoints in @integration_stubs scenarios (openspec/changes/integration-webhook-out). Real
# addresses are stubbed with WebMock (slack_stubs.rb blocks every other outside request) and DNS is
# answered here, so the real WebhookClient — address checks, pinned IP, signing — runs unchanged.
module WebhookStubs
  # A documentation address (TEST-NET-3): public, never routed
  PUBLIC_IP = "203.0.113.10".freeze

  def webhook_dns
    @webhook_dns ||= Hash.new(PUBLIC_IP).merge("localhost" => "127.0.0.1")
  end

  def webhook_requests
    @webhook_requests ||= []
  end

  # Every POST to the address is recorded (headers, raw body), then answered with the scripted
  # responses in turn; the last one repeats
  def stub_webhook_endpoint(url, *responses)
    calls = 0
    stub_request(:post, url).to_return do |request|
      webhook_requests << { headers: request.headers, body: request.body }
      response = responses[[calls, responses.size - 1].min]
      calls += 1
      response
    end
  end
end
World(WebhookStubs)

# E3 — the delivery job's waits, recorded (the inline adapter runs retries at once)
module WebhookRetryWaits
  mattr_accessor :waits, default: []

  def retry_job(options = {})
    WebhookRetryWaits.waits << options[:wait]
    super
  end
end
IntegrationDeliveryJob.prepend(WebhookRetryWaits)

Before("@integration_stubs") do
  dns = webhook_dns
  WebhookAddress.test_resolver = ->(host) { [dns[host]] }
  WebhookRetryWaits.waits = []
end

After("@integration_stubs") do
  WebhookAddress.test_resolver = nil
end
