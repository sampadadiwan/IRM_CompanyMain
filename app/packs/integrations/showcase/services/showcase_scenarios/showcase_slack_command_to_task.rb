# Showcase scenario (integration-showcase M1, slack-capture H11): `/caphive task …` creates a task on
# the LP, due on the date given and assigned to the person named.
class ShowcaseSlackCommandToTask < IntegrationShowcaseScenario
  scenario key: "slack_command_to_task", title: "Slack command → task", milestone: "M1",
           description: "/caphive task … creates a task for the right person."

  step "Allow saving from Slack", side: "caphive", method_name: :switch_on
  step "Type /caphive task in Slack", side: "vendor", method_name: :command
  step "The task is on Showcase LP 02", side: "caphive", method_name: :task_saved

  def ready_checks
    super + [{ ok: showcase&.slack_connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def switch_on
    ShowcaseSlackCapture.switch_on!(showcase.slack_connection, user)
    Result.of(caphive: "Allow saving from Slack is on")
  end

  def command
    connection = showcase.slack_connection
    due = Time.zone.today + 7
    ctx["text"] = "send the side letter draft #{ShowcaseSlackCapture.tag}"
    text = "task Showcase LP 02: #{ctx['text']} due #{due.strftime('%b %-d')} @#{user.first_name}"
    response = SlackMockCaller.new(connection).slash_command(text, ShowcaseSlackCapture.slack_user(connection, user))
    reply = ShowcaseSlackCapture.reply_text(response)
    check!(reply.start_with?("Saved to Showcase LP 02 as a task"), expected: "Saved to Showcase LP 02 as a task …", got: reply.presence || "HTTP #{response.status}")
    Result.of(vendor: "/caphive #{text} → #{reply.gsub(/<[^|>]+\|([^>]+)>/, '\1')}")
  end

  def task_saved
    lp = ShowcaseSlackCapture.lp(showcase, 2)
    task = Task.where(owner: lp).order(:id).last
    check!(task&.details&.to_plain_text.to_s.include?(ctx["text"]) && task.assigned_to_id == user.id,
           expected: "a task on Showcase LP 02 for #{user.full_name}", got: task ? "#{task.details.to_plain_text.truncate(60)} for #{task.assigned_to&.full_name}" : "no task")
    Result.of(caphive: "Task for #{user.full_name}, due #{I18n.l(task.due_date)}",
              links: [{ "label" => "Open LP", "path" => url_helpers.investor_path(lp) }])
  end
end
