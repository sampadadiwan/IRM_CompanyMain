# Console helpers for the simulated Slack's capture tools (integration-showcase M1)
module SlackSimulatorCaptureHelper
  # The investors the form offers: its own options (several matches), else CapHive's search answer for
  # the user the form was opened for — asked the way Slack asks (block_suggestion, signed)
  def slack_sim_owner_options(connection, view, owner_element)
    options = Array(owner_element["options"])
    if options.empty?
      users = connection.integration_simulated_records.live.of_type("User")
      user = users.find_by(external_id: view.fields["user"]) || users.first
      body = ActiveRecord::Base.connected_to(role: :writing) { SlackMockCaller.new(connection).block_suggestion("", user).body } if user
      options = Array(JSON.parse(body.presence || "{}")["options"])
    end
    options.map { |o| [o.dig("text", "text"), o["value"]] }
  rescue JSON::ParserError
    []
  end
end
