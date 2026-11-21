# Showcase scenario (integration-showcase M1): an LP's remittance becomes Paid; Slack says how many of
# the call's investors have paid — with the LP's name and amount only when investor details are on for
# that channel (integration-connections D14).
class ShowcaseLpPaysToSlack < IntegrationShowcaseScenario
  scenario key: "lp_pays_to_slack", title: "LP pays → Slack", milestone: "M1",
           description: "Record an LP's full payment; Slack says how many have paid (with names if switched on)."

  step "Subscribe the Slack connection to Investor payment received in full", side: "caphive", method_name: :subscribe
  step "A call with a remittance for each of the 20 LPs", side: "caphive", method_name: :create_call
  step "Record Showcase LP 01's full payment", side: "caphive", method_name: :record_payment
  step "The delivery job sends it", side: "caphive", method_name: :deliver
  step "Slack says how many have paid", side: "vendor", method_name: :message_arrives

  def ready_checks
    super + [{ ok: showcase&.slack_connection&.deliverable?, label: "Simulated Slack connection is connected", fix: nil }]
  end

  def subscribe
    ShowcaseSlackEvents.subscribe!(showcase.slack_connection, "capital_remittance.paid")
    details = showcase.slack_connection.settings_hash["include_investor_details"] == true
    Result.of(caphive: "Events: Investor payment received in full is on · investor names #{details ? 'on' : 'off'}",
              links: [{ "label" => "Events tab", "path" => url_helpers.integration_connection_path(showcase.slack_connection, tab: "events") }])
  end

  def create_call
    call = ShowcaseSlackEvents.create_call!(showcase, user, approved: true)
    count = ShowcaseSlackEvents.create_remittances!(call)
    ctx["call_id"] = call.id
    Result.of(caphive: "#{call.name} · #{count} remittances, all Pending",
              links: [{ "label" => "Open call", "path" => url_helpers.capital_call_path(call) }])
  end

  def record_payment
    connection = showcase.slack_connection
    ctx["since_id"] = connection.integration_simulated_records.maximum(:id).to_i
    remittance = CapitalRemittance.where(capital_call_id: ctx["call_id"], entity_id: entity.id).order(:id).first
    remittance.collected_amount_cents = remittance.call_amount_cents
    remittance.status = "Paid"
    remittance.save!(validate: false)
    run = connection.integration_sync_runs.where(event_name: "capital_remittance.paid", subject: remittance).last
    check!(run.present?, expected: "one Activity entry for the event", got: "none")
    ctx["run_id"] = run.id
    Result.of(caphive: "#{remittance.investor_name}: Paid · Activity: Investor payment received in full, #{run.display_status}")
  end

  def deliver = ShowcaseSlackEvents.deliver!(showcase.slack_connection, ctx["run_id"], self)

  def message_arrives
    message = ShowcaseSlackEvents.new_message(showcase.slack_connection, ctx["since_id"])
    check!(message&.fields&.dig("text").to_s.end_with?("1 of #{IntegrationShowcaseSeed::LP_COUNT} investors paid."),
           expected: "\"… 1 of #{IntegrationShowcaseSeed::LP_COUNT} investors paid.\" in #simulated",
           got: message ? message.fields["text"].inspect : "no new message")
    Result.of(vendor: "#{message.fields['channel']}: #{message.fields['text']}")
  end
end
