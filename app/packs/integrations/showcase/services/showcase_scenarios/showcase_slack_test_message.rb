# Showcase scenario: CapHive sends a test message to the simulated Slack workspace, and it lands in the
# channel exactly as Slack would store it. Proves the runner and the simulated Slack end to end
# (integration-showcase; integration-simulated-systems H2).
class ShowcaseSlackTestMessage < IntegrationShowcaseScenario
  scenario key: "slack_test_message", title: "Send test message → Slack", milestone: "M1",
           description: "CapHive's real Slack client posts a test message; the simulated workspace receives it."

  step "Send a test message from the connection", side: "caphive", method_name: :send_test_message
  step "The message arrives in #simulated", side: "vendor", method_name: :message_arrives

  def ready_checks
    connection = showcase&.slack_connection
    super + [{ ok: connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def send_test_message
    connection = showcase.slack_connection
    ctx["since_id"] = connection.integration_simulated_records.maximum(:id).to_i
    connection.connector.test_message(connection)
    connection.record_success!
    Result.of(caphive: "Sent from #{connection.name}",
              links: [{ "label" => "Open connection", "path" => url_helpers.integration_connection_path(connection) }])
  end

  def message_arrives
    connection = showcase.slack_connection
    message = connection.integration_simulated_records.live.of_type("Message").where(id: (ctx["since_id"].to_i + 1)..).last
    text = connection.connector.welcome_text(connection)
    check!(message&.fields&.dig("text") == text,
           expected: "#{text.inspect} in #simulated", got: message ? message.fields["text"].inspect : "no new message")
    Result.of(vendor: "#{message.fields['channel']}: #{message.fields['text']}")
  end
end
