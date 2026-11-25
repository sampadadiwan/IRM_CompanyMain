# What the three storage mocks share (document-storage-sync ⑧): the fault check, the bearer token check, JSON
# answers, and reading a request's body as bytes. Each vendor's mock answers its own URLs and error shapes.
class DocumentStorageMockApi
  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    @entity_id = env["integrations.entity_id"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(request, fault)
    end

    route(request)
  end

  private

  def drive = @drive ||= DocumentStorageSimulatedDrive.new(@connection, case_sensitive: case_sensitive?)
  def case_sensitive? = false

  # A live access token: the connection's own (an expired one, set by a feature, is refused once)
  # During sign-in there is no connection yet: a token this mock issued to the same firm is live
  def live_token?(request)
    token = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")
    return @entity_id.present? && token.include?("-SIM-E#{@entity_id}-") if @connection.nil?

    live = @connection&.credentials_hash&.dig("access_token")
    expired = @connection&.settings_hash&.dig("simulated_expired_token")
    live.present? && secure_eq(token, live) && !(expired.present? && secure_eq(token, expired))
  end

  def secure_eq(a, b) = ActiveSupport::SecurityUtils.secure_compare(a.to_s, b.to_s)

  def body_bytes(request)
    request.body.rewind
    request.body.read.to_s.b
  end

  def json_body(request)
    parsed = JSON.parse(body_bytes(request).force_encoding(Encoding::UTF_8))
    parsed.is_a?(Hash) ? parsed : {}
  rescue JSON::ParserError
    {}
  end

  def json(status, body, extra_headers = {})
    [status, { "Content-Type" => "application/json" }.merge(extra_headers), [body.to_json]]
  end

  # A percent-encoded path segment ("+" stays a plus, as in a URL path)
  def decode(segment) = URI.decode_uri_component(segment.to_s).force_encoding(Encoding::UTF_8)

  def new_token(prefix) = "#{prefix}-SIM-E#{@entity_id}-#{SecureRandom.alphanumeric(48)}"
end
