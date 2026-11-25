# Showcase scenario (integration-showcase M1): a capital call is approved in CapHive; the team's simulated
# Slack channel gets one message with the call, fund, amount, due date and an "Open in CapHive" link.
# The event observer, publisher, delivery job and Slack client all run for real; only Slack is simulated.
class ShowcaseCallApprovedToSlack < IntegrationShowcaseScenario
  scenario key: "call_approved_to_slack", title: "Call approved → Slack", milestone: "M1",
           description: "Approve a capital call; the team's Slack channel is told."

  step "Subscribe the Slack connection to Capital call approved", side: "caphive", method_name: :subscribe
  step "Create a capital call for Showcase Fund I", side: "caphive", method_name: :create_call
  step "Approve the call", side: "caphive", method_name: :approve_call
  step "The delivery job sends it", side: "caphive", method_name: :deliver
  step "The message arrives in #simulated", side: "vendor", method_name: :message_arrives

  def ready_checks
    super + [{ ok: showcase&.slack_connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def subscribe
    ShowcaseSlackEvents.subscribe!(showcase.slack_connection, "capital_call.approved")
    Result.of(caphive: "Events: Capital call approved is on")
  end

  def create_call
    call = ShowcaseSlackEvents.create_call!(showcase, user)
    ctx["call_id"] = call.id
    Result.of(caphive: "#{call.name} · not approved",
              links: [{ "label" => "Open call", "path" => url_helpers.capital_call_path(call) }])
  end

  def approve_call
    connection = showcase.slack_connection
    ctx["since_id"] = connection.integration_simulated_records.maximum(:id).to_i
    call = CapitalCall.find_by!(id: ctx["call_id"], entity_id: entity.id)
    call.approved = true
    call.approved_by_user = user
    call.save!(validate: false)
    run = connection.integration_sync_runs.where(event_name: "capital_call.approved", subject: call).last
    check!(run.present?, expected: "one Activity entry for the event", got: "none")
    ctx["run_id"] = run.id
    Result.of(caphive: "Approved · Activity: Capital call approved, #{run.display_status}",
              links: [{ "label" => "Activity", "path" => url_helpers.integration_connection_path(connection, tab: "activity") }])
  end

  def deliver = ShowcaseSlackEvents.deliver!(showcase.slack_connection, ctx["run_id"], self)

  def message_arrives
    message = ShowcaseSlackEvents.new_message(showcase.slack_connection, ctx["since_id"])
    call = CapitalCall.find_by!(id: ctx["call_id"], entity_id: entity.id)
    check!(message&.fields&.dig("text").to_s.start_with?("Capital call #{call.name} approved for #{showcase.fund.name}"),
           expected: "\"Capital call #{call.name} approved …\" in #simulated", got: message ? message.fields["text"].inspect : "no new message")
    Result.of(vendor: "#{message.fields['channel']}: #{message.fields['text']}")
  end
end
