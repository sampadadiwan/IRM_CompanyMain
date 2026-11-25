# Showcase scenario (integration-showcase M1, slack-capture H12): `/caphive event …` puts a meeting on
# the LP's calendar at the times given.
class ShowcaseSlackCommandToEvent < IntegrationShowcaseScenario
  scenario key: "slack_command_to_event", title: "Slack command → event", milestone: "M1",
           description: "/caphive event … puts a meeting on the LP's calendar."

  step "Allow saving from Slack", side: "caphive", method_name: :switch_on
  step "Type /caphive event in Slack", side: "vendor", method_name: :command
  step "The meeting is on Showcase LP 03's calendar", side: "caphive", method_name: :event_saved

  def ready_checks
    super + [{ ok: showcase&.slack_connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def switch_on
    ShowcaseSlackCapture.switch_on!(showcase.slack_connection, user)
    Result.of(caphive: "Allow saving from Slack is on")
  end

  def command
    connection = showcase.slack_connection
    day = Time.zone.today + 5
    ctx["title"] = "AGM follow-up call #{ShowcaseSlackCapture.tag}"
    text = "event Showcase LP 03: #{ctx['title']} #{day.strftime('%b %-d')} 15:00-15:30"
    response = SlackMockCaller.new(connection).slash_command(text, ShowcaseSlackCapture.slack_user(connection, user))
    reply = ShowcaseSlackCapture.reply_text(response)
    check!(reply.start_with?("Saved to Showcase LP 03's calendar"), expected: "Saved to Showcase LP 03's calendar …", got: reply.presence || "HTTP #{response.status}")
    Result.of(vendor: "/caphive #{text} → #{reply.gsub(/<[^|>]+\|([^>]+)>/, '\1')}")
  end

  def event_saved
    lp = ShowcaseSlackCapture.lp(showcase, 3)
    event = Event.where(owner: lp, title: ctx["title"]).last
    check!(event.present? && event.start_time.strftime("%H:%M") == "15:00", expected: "#{ctx['title']} at 15:00", got: event ? event.start_time.to_s : "no event")
    Result.of(caphive: "#{event.title}, #{I18n.l(event.start_time)}–#{event.end_time.strftime('%H:%M')}",
              links: [{ "label" => "Open LP", "path" => url_helpers.investor_path(lp) }])
  end
end
