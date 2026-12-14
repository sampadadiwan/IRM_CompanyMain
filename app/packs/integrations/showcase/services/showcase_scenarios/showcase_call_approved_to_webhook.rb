# Showcase scenario (integration-webhook-out H6, D11): a capital call is approved in CapHive; the firm's
# simulated webhook receiver gets one signed JSON message, and its signature checks out with the
# endpoint's secret. The event observer, publisher, delivery job, signing and HTTP client all run for
# real; only the receiver is simulated.
class ShowcaseCallApprovedToWebhook < IntegrationShowcaseScenario
  scenario key: "call_approved_to_webhook", title: "Call approved → webhook", milestone: "Webhook",
           description: "Approve a capital call; any system with a webhook receives it, signed.", vendor: "Webhook receiver"

  step "Subscribe the webhook endpoint to Capital call approved", side: "caphive", method_name: :subscribe
  step "Create a capital call for Showcase Fund I", side: "caphive", method_name: :create_call
  step "Approve the call", side: "caphive", method_name: :approve_call
  step "The delivery job signs and posts it", side: "caphive", method_name: :deliver
  step "The receiver gets it and the signature is valid", side: "vendor", method_name: :message_arrives

  def ready_checks
    super + [{ ok: showcase&.webhook_connection&.deliverable?,
               label: "Simulated webhook receiver is connected (Prepare again to add it)", fix: :prepare }]
  end

  def subscribe
    ShowcaseSlackEvents.subscribe!(connection, "capital_call.approved")
    Result.of(caphive: "Events: Capital call approved is on")
  end

  def create_call
    call = ShowcaseSlackEvents.create_call!(showcase, user)
    ctx["call_id"] = call.id
    Result.of(caphive: "#{call.name} · not approved",
              links: [{ "label" => "Open call", "path" => url_helpers.capital_call_path(call) }])
  end

  def approve_call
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

  def deliver = ShowcaseSlackEvents.deliver!(connection, ctx["run_id"], self)

  def message_arrives
    delivery = connection.integration_simulated_records.live.of_type("Delivery").where(id: (ctx["since_id"].to_i + 1)..).order(:id).last
    call = CapitalCall.find_by!(id: ctx["call_id"], entity_id: entity.id)
    fields = delivery&.fields || {}
    check!(fields["event"] == "capital_call.approved" && fields.dig("body", "data", "subject", "name") == call.name,
           expected: "a capital_call.approved message naming #{call.name}", got: delivery ? fields.slice("event", "delivery_id").inspect : "nothing arrived")
    check!(fields["signature"] == "valid", expected: "signature valid", got: "signature #{fields['signature']}")
    Result.of(vendor: "#{fields['event']} · #{fields['delivery_id']} · signature valid",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(connection) }])
  end

  private

  def connection = showcase.webhook_connection
end
