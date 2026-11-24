# "Send all figures" (salesforce-connector D2): one delivery entry for every matched record, handed to
# the M1 delivery job so retries and Activity work exactly as for events. Worked example H11.
module IntegrationSendAll
  module_function

  # force: salesforce-two-way-sync H4 — every record, even ones whose figures haven't changed since they were sent
  def call(connection, user, force: false)
    payload = { "event" => "figures.all" }
    payload["force"] = true if force
    run = IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "event_delivery",
                                     trigger: "manual", event_name: "figures.all", status: "queued", queued_at: Time.current,
                                     created_by: user, payload:)
    IntegrationDeliveryJob.perform_later(run.id)
    run
  end
end
