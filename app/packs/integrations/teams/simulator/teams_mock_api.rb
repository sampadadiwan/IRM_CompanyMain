# The simulated Teams channel (openspec/changes/teams-alerts D5): answers a Workflows address as Teams
# does — 202 Accepted for a valid Adaptive Card message, 400 for anything else, 404 once the workflow is
# gone — and records each card as a Message for the simulator console, with its text as the channel shows it.
class TeamsMockApi
  def hosts = [TeamsProvider::SIMULATED_HOST]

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

  def receive(request)
    url = @connection&.credentials_hash&.dig("url")
    return text(404, '{"error":{"code":"WorkflowNotFound"}}') unless request.post? && url.present? && request.url == url && !@connection.disconnected?

    payload = JSON.parse(request.body.read.to_s)
    card = card_of(payload)
    return text(400, '{"error":{"code":"InvalidRequestContent","message":"The message is not an Adaptive Card"}}') unless card

    runs = Array(card["body"]).flat_map { |block| Array(block["inlines"]) }
    IntegrationSimulatedRecord.write!(@connection, "Message",
                                      { "text" => runs.map { |r| r["weight"] == "Bolder" ? "**#{r['text']}**" : r["text"] }.join,
                                        "link" => Array(card["actions"]).first&.dig("url"), "card" => card }, origin: "mock")
    [202, { "Content-Type" => "text/plain" }, [""]]
  rescue JSON::ParserError, IntegrationSimulatorSchema::Invalid
    text(400, '{"error":{"code":"InvalidRequestContent"}}')
  end

  def card_of(payload)
    return nil unless payload.is_a?(Hash) && payload["type"] == "message"

    attachment = Array(payload["attachments"]).find { |a| a.is_a?(Hash) && a["contentType"] == TeamsCardBuilder::CARD }
    content = attachment&.dig("content")
    content if content.is_a?(Hash) && content["type"] == "AdaptiveCard"
  end

  # refused → 404 (workflow deleted/turned off), unavailable → 502, rate_limited → 429 + Retry-After, field_rejected → 400
  def fault_response(fault)
    case fault["kind"]
    when "refused" then text(404, '{"error":{"code":"WorkflowNotFound"}}')
    when "rate_limited" then [429, { "Content-Type" => "application/json", "Retry-After" => "30" }, ['{"error":{"code":"WorkflowTriggerIsThrottled"}}']]
    when "unavailable" then text(502, '{"error":{"code":"BadGateway"}}')
    else text(400, '{"error":{"code":"InvalidRequestContent"}}')
    end
  end

  def text(status, body)
    [status, { "Content-Type" => "application/json" }, [body]]
  end
end
