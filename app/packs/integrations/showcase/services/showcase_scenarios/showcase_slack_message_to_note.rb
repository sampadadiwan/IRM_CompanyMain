# Showcase scenario (integration-showcase M1, slack-capture H6/H7): a Slack user saves a message to
# CapHive with the message shortcut; CapHive opens its form in Slack; the user picks the LP and saves;
# the note appears on the LP as that user. Only Slack is simulated.
class ShowcaseSlackMessageToNote < IntegrationShowcaseScenario
  scenario key: "slack_message_to_note", title: "Slack message → note", milestone: "M1",
           description: "A Slack user saves a message to CapHive; it becomes a note on the LP."

  step "Allow saving from Slack", side: "caphive", method_name: :switch_on
  step "A message is posted in #simulated", side: "vendor", method_name: :post_message
  step "Save to CapHive on the message: CapHive opens its form", side: "vendor", method_name: :open_form
  step "Pick Showcase LP 01 and save", side: "vendor", method_name: :submit_form
  step "The note is on Showcase LP 01", side: "caphive", method_name: :note_saved

  def ready_checks
    super + [{ ok: showcase&.slack_connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def switch_on
    reconnected = ShowcaseSlackCapture.switch_on!(showcase.slack_connection, user)
    Result.of(caphive: "Capture tab: Allow saving from Slack is on#{' (reconnected for the extra permissions)' if reconnected}",
              links: [{ "label" => "Capture tab", "path" => url_helpers.integration_connection_path(showcase.slack_connection, tab: "capture") }])
  end

  def post_message
    connection = showcase.slack_connection
    poster = ShowcaseSlackCapture.slack_user(connection, user)
    message = IntegrationSimulatedRecord.write!(connection, "Message", {
                                                  "channel" => connection.settings_hash["channel"].presence || "#simulated", "user" => poster.external_id,
                                                  "text" => "Showcase LP 01 called: wants to increase their commitment in Fund II (run #{ShowcaseSlackCapture.tag})"
                                                }, origin: "console", user:)
    ctx["message_id"] = message.id
    Result.of(vendor: "#{poster.fields['name']}: #{message.fields['text']}")
  end

  def open_form
    connection = showcase.slack_connection
    since = connection.integration_simulated_records.maximum(:id).to_i
    message = connection.integration_simulated_records.find(ctx["message_id"])
    SlackMockCaller.new(connection).message_action(message, ShowcaseSlackCapture.slack_user(connection, user))
    view = connection.integration_simulated_records.live.of_type("View").where(id: (since + 1)..).last
    check!(view.present?, expected: "CapHive opens its form (views.open)", got: "no form opened")
    ctx["view_id"] = view.id
    Result.of(vendor: "Form “Save to CapHive” opened with the message text")
  end

  def submit_form
    connection = showcase.slack_connection
    view = connection.integration_simulated_records.find(ctx["view_id"])
    message = connection.integration_simulated_records.find(ctx["message_id"])
    values = { "kind" => "note", "owner" => ShowcaseSlackCapture.lp(showcase, 1).id, "on" => Time.zone.today.iso8601,
               "text" => message.fields["text"] }
    response = SlackMockCaller.new(connection).view_submission(view, values, ShowcaseSlackCapture.slack_user(connection, user))
    body = JSON.parse(response.body.presence || "{}")
    shown = body.dig("view", "blocks", 0, "text", "text").to_s
    check!(body["response_action"] == "update", expected: "Saved to Showcase LP 01", got: body["errors"]&.values&.join(" ") || "HTTP #{response.status}")
    view.update!(fields: view.fields.merge("status" => "submitted", "result" => shown.first(2000)))
    Result.of(vendor: shown.gsub(/<[^|>]+\|([^>]+)>/, '\1'))
  end

  def note_saved
    lp = ShowcaseSlackCapture.lp(showcase, 1)
    message = showcase.slack_connection.integration_simulated_records.find(ctx["message_id"])
    note = Note.where(owner: lp, user:).order(:id).last
    check!(note&.details&.to_plain_text.to_s.include?(message.fields["text"]), expected: "a note on Showcase LP 01 by #{user.full_name}",
                                                                               got: note ? note.details.to_plain_text.truncate(80) : "no note")
    Result.of(caphive: "Note on Showcase LP 01 by #{user.full_name}, tagged slack",
              links: [{ "label" => "Open LP", "path" => url_helpers.investor_path(lp) }])
  end
end
