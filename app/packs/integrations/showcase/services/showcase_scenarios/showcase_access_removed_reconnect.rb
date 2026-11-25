# Showcase scenario (integration-showcase H5): Slack removes CapHive's access; the next message is refused;
# the connection shows Needs reconnecting and the firm's admins get one alert; a (simulated) reconnect
# restores it and messages flow again. Every step runs CapHive's real code; only Slack is simulated.
class ShowcaseAccessRemovedReconnect < IntegrationShowcaseScenario
  scenario key: "access_removed_reconnect", title: "Access removed → reconnect", milestone: "M1",
           description: "Slack refuses CapHive; one alert; reconnect; messages flow again."

  step "Slack removes CapHive's access", side: "vendor", method_name: :remove_access
  step "CapHive sends a message and is refused", side: "caphive", method_name: :refused
  step "Admins alerted once; the connection asks to reconnect", side: "caphive", method_name: :alerted
  step "Reconnect through Slack's permission page", side: "caphive", method_name: :reconnect
  step "Messages arrive again", side: "vendor", method_name: :delivered_again

  def ready_checks
    connection = showcase&.slack_connection
    super + [{ ok: connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def remove_access
    connection = showcase.slack_connection
    IntegrationSimulatorFault.set!(connection, kind: "refused", scope: "every")
    ctx["alerts_before"] = alert_events(connection).count
    Result.of(vendor: "CapHive's app removed from the Simulated workspace",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(connection) }])
  end

  def refused
    connection = showcase.slack_connection
    begin
      connection.connector.test_message(connection)
    rescue IntegrationProvider::Refused => e
      connection.mark_needs_reconnect!("Slack refused the test message")
      return Result.of(caphive: "Slack refused the message (#{e.message})")
    end
    check!(false, expected: "Slack refuses the message", got: "it was delivered")
  end

  def alerted
    connection = showcase.slack_connection.reload
    alerts = alert_events(connection).count - ctx["alerts_before"].to_i
    check!(connection.needs_reconnect? && alerts == 1, expected: "Needs reconnecting, 1 alert",
                                                       got: "#{connection.status}, #{alerts} alert(s)")
    Result.of(caphive: "Needs reconnecting · 1 alert to the firm's admins",
              links: [{ "label" => "Open connection", "path" => url_helpers.integration_connection_path(connection) }])
  end

  # The same exchange the simulated permission page completes, run headlessly; Slack gives access back
  def reconnect
    connection = showcase.slack_connection
    IntegrationSimulatorFault.clear!(connection)
    provider = connection.connector
    code = IntegrationSimulatedConsent.issue!(provider_key: provider.key, entity_id: entity.id, user_id: user&.id,
                                              redirect_uri: provider.redirect_uri, choice: provider.simulated_default_choice)
    grant = provider.exchange_code(code:, simulated: true, entity_id: entity.id)
    connection.reconnect!(grant, user)
    check!(connection.reload.status == "connected", expected: "Connected", got: connection.status)
    Result.of(caphive: "Reconnected · Connected")
  end

  def delivered_again
    connection = showcase.slack_connection
    since = connection.integration_simulated_records.maximum(:id).to_i
    connection.connector.test_message(connection)
    connection.record_success!
    message = connection.integration_simulated_records.live.of_type("Message").where(id: (since + 1)..).last
    check!(message.present?, expected: "a new message in #simulated", got: "none")
    Result.of(vendor: "#{message.fields['channel']}: #{message.fields['text']}")
  end

  private

  def alert_events(connection)
    Noticed::Event.where(type: "IntegrationConnectionNotifier", record: connection)
                  .select { |event| event.params[:kind].to_s == "needs_reconnect" || event.params["kind"].to_s == "needs_reconnect" }
  end
end
