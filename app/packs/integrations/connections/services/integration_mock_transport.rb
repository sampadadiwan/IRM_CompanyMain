# The Faraday adapter for simulated connections (openspec/changes/integration-simulated-systems, D2).
# CapHive's real client builds the real request (vendor URL, headers, body); this adapter hands it to
# the vendor's in-process mock API instead of the network, logs the call, and returns the mock's
# answer as an ordinary Faraday response. It never opens a socket.
# Worked examples X1 (nothing leaves CapHive), H4 (logged).
class IntegrationMockTransport < Faraday::Adapter
  # A host the mock doesn't own: refused like any other rejected request, never sent anywhere
  class NoMock < IntegrationProvider::Rejected; end

  # Faraday connection for a simulated connection, or for a simulated sign-in (connection nil)
  def self.connection_for(provider_key:, connection: nil, entity_id: nil)
    Faraday.new do |f|
      f.adapter self, provider_key:, connection:, entity_id: entity_id || connection&.entity_id
    end
  end

  def call(env)
    super
    options = @connection_options
    mock = IntegrationMockApis.for(options[:provider_key])
    url = env.url.to_s
    raise NoMock, "No #{options[:provider_key]} mock for #{env.url.host}" unless mock.hosts.include?(env.url.host) # X1

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    rack_env = Rack::MockRequest.env_for(url, method: env.method.to_s.upcase, input: env.body.to_s)
    env.request_headers.each { |name, value| rack_env["HTTP_#{name.to_s.upcase.tr('-', '_')}"] = value }
    rack_env["CONTENT_TYPE"] = env.request_headers["Content-Type"] if env.request_headers["Content-Type"]
    rack_env["integrations.connection"] = options[:connection]
    rack_env["integrations.entity_id"] = options[:entity_id]
    # The mock stands in for an outside system, so its writes (records, log) go to the primary even
    # when CapHive's request is a GET running read-only (DatabaseSelector) — e.g. the sign-in callback
    status, headers, body = ActiveRecord::Base.connected_to(role: :writing) do
      status, headers, body_parts = mock.call(rack_env)
      text = +""
      body_parts.each { |part| text << part }
      log(options, env, url, status, headers, text, started, rack_env["integrations.fault"])
      [status, headers, text]
    end
    save_response(env, status, body, headers)
    @app.call(env)
  end

  private

  def log(options, env, url, status, headers, body, started, fault)
    entity_id = options[:entity_id]
    return unless entity_id

    IntegrationSimulatedApiCall.record!(
      entity_id:, connection: options[:connection], direction: "outbound", method: env.method, url:,
      request_headers: env.request_headers, request_body: env.body, status:, response_headers: headers,
      response_body: body, duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
      fault:
    )
  end
end
