# Shared steps for the showcase's Slack → CapHive scenarios (integration-showcase M1): capture switched
# on (after a simulated reconnect when the connection predates the capture permissions), and the
# simulated Slack user who is the person running the showcase. Requests go to CapHive's real inbound
# endpoint, signed as the simulated Slack app (SlackMockCaller).
module ShowcaseSlackCapture
  module_function

  def switch_on!(connection, user)
    reconnected = false
    unless connection.connector.capture_ready?(connection)
      provider = connection.connector
      code = IntegrationSimulatedConsent.issue!(provider_key: provider.key, entity_id: connection.entity_id, user_id: user&.id,
                                                redirect_uri: provider.redirect_uri, choice: provider.simulated_default_choice)
      connection.reconnect!(provider.exchange_code(code:, simulated: true, entity_id: connection.entity_id), user)
      reconnected = true
    end
    connection.reload.update!(settings: connection.settings_hash.merge("capture_enabled" => true, "capture_kinds" => IntegrationCaptureKinds.keys))
    reconnected
  end

  # The simulated Slack user with the runner's email (added if the user joined after Prepare)
  def slack_user(connection, user)
    users = connection.integration_simulated_records.live.of_type("User")
    users.find { |u| u.fields["email"].to_s.casecmp?(user.email) } ||
      IntegrationSimulatedRecord.write!(connection, "User", { "name" => user.full_name.presence || user.email, "email" => user.email },
                                        origin: "seed")
  end

  def lp(showcase, number)
    Investor.where(entity_id: showcase.entity_id).find_by!(investor_name: format("Showcase LP %02d", number))
  end

  # A letters-only run tag, so a title never looks like a date or time to the command parser
  def tag = Array.new(4) { ("A".."Z").to_a.sample }.join

  def reply_text(response)
    JSON.parse(response.body.presence || "{}")["text"].to_s
  rescue JSON::ParserError
    ""
  end
end
