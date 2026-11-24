# The simulated webhook receiver (openspec/changes/integration-webhook-out D10): what a firm's
# developer would build, run in process for simulated connections. It checks the signature with the
# connection's secrets, records each message as a Delivery for the simulator console, and answers as
# a real receiver would — including the faults set in the console. Worked examples H5, E7.
class WebhookMockApi
  def hosts = [WebhookProvider::SIMULATED_HOST]

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(fault)
    end

    receive(request)
  end

  private

  # Only the connection's own address receives; anything else is a 404, as at a real receiver
  def receive(request)
    url = @connection&.settings_hash&.dig("url")
    return text(404, "not found") unless request.post? && url.present? && request.url == url && !@connection.disconnected?

    body = request.body.read.to_s
    payload = JSON.parse(body)
    signature = request.get_header("HTTP_X_CAPHIVE_SIGNATURE").to_s
    valid = WebhookSignature.valid?(signature, body, @connection.connector.signing_secrets(@connection))
    IntegrationSimulatedRecord.write!(@connection, "Delivery",
                                      { "event" => request.get_header("HTTP_X_CAPHIVE_EVENT").to_s,
                                        "delivery_id" => request.get_header("HTTP_X_CAPHIVE_DELIVERY").to_s,
                                        "attempt" => request.get_header("HTTP_X_CAPHIVE_ATTEMPT").to_i,
                                        "signature" => valid ? "valid" : "invalid",
                                        "signatures" => signature.scan(/(?:\A|,)v1=/).size, "body" => payload }, origin: "mock")
    # A receiver that can't verify the message refuses it (as the receiver guide's example does)
    valid ? text(200, "ok") : text(401, "invalid signature")
  rescue JSON::ParserError
    text(400, "invalid json")
  rescue IntegrationSimulatorSchema::Invalid
    text(400, "invalid message")
  end

  # D10 — the faults: refused → 410 (gone), unavailable → 503, rate_limited → 429 + Retry-After,
  # field_rejected → 400
  def fault_response(fault)
    case fault["kind"]
    when "refused" then text(410, "gone")
    when "rate_limited" then [429, { "Content-Type" => "text/plain", "Retry-After" => "30" }, ["rate limited"]]
    when "unavailable" then text(503, "service unavailable")
    else text(400, "rejected")
    end
  end

  def text(status, body)
    [status, { "Content-Type" => "text/plain" }, [body]]
  end
end
