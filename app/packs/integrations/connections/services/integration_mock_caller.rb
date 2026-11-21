# The vendor's side of calls into CapHive (integration-simulated-systems D10): builds the vendor's
# request, signs it the vendor's way, and sends it in process through CapHive's full Rack stack
# (routing, middleware, CSRF exemptions, controllers) to our real endpoint. Our code stays real; only
# the vendor is played. Every call is logged as an inbound API call. Worked examples H8, X12.
class IntegrationMockCaller
  class NotCapHive < StandardError; end

  REGISTRY = { "slack" => "SlackMockCaller" }.freeze

  def self.for(key, connection)
    name = REGISTRY[key.to_s] || raise(IntegrationMockApis::Unknown, "No mock caller for #{key.to_s.truncate(40)}")
    { "SlackMockCaller" => SlackMockCaller }.fetch(name).new(connection)
  end

  attr_reader :connection

  def initialize(connection)
    @connection = connection
  end

  # X12 — only a path inside CapHive; an absolute URL to anywhere else is refused, nothing sent
  def deliver(path:, body:, headers: {}, method: "POST")
    raise NotCapHive, "The mock caller only delivers to CapHive" unless path.to_s.start_with?("/") && !path.to_s.start_with?("//")

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    # Its own thread: the vendor's request is a separate request with a fresh execution state. Run on
    # the caller's thread, a request made while CapHive is serving another one (the console, the
    # showcase) has Rails' executor reset — and corrupt — the outer request's state.
    response = Thread.new do
      Rack::MockRequest.new(Rails.application).request(method, path, headers.merge(input: body, "HTTP_HOST" => caphive_host))
    end.value
    IntegrationSimulatedApiCall.record!(
      entity_id: connection.entity_id, connection:, direction: "inbound", method:, url: "#{caphive_host}#{path}",
      request_headers: headers.transform_keys { |k| k.to_s.delete_prefix("HTTP_").tr("_", "-") }, request_body: body,
      status: response.status, response_headers: response.headers.to_h, response_body: response.body,
      duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    )
    response
  end

  private

  def caphive_host
    URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000")).host
  end
end
