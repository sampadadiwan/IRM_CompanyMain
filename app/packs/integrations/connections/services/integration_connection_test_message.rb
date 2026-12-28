# Sends a connection's test message and records it as an Activity entry (integration-connections H17,
# X15). Send test message calls it, and so does a connect for connectors that post a welcome
# (slack-firm-owned-app D7): one message, one Activity entry kind, the same refusal handling. A welcome
# Slack refuses never undoes the connection.
module IntegrationConnectionTestMessage
  Result = Data.define(:sent, :message)

  module_function

  # @return [Result] whether it was sent, and the words for the admin
  def call(connection, user:)
    run = IntegrationSyncRun.create!(entity_id: connection.entity_id, integration_connection: connection, kind: "test_message",
                                     trigger: "manual", status: "running", created_by: user, queued_at: Time.current,
                                     started_at: Time.current, attempts: 1)
    deliver(connection, run)
  end

  def deliver(connection, run)
    label = connection.provider_label
    connection.connector.test_run(connection, run)
    run.update!(status: "succeeded", finished_at: Time.current)
    connection.record_success!
    Result.new(sent: true, message: "Test message sent")
  rescue IntegrationProvider::Refused
    # X15 / X7 — access refused: Needs reconnecting, one alert
    fail_run(run, "#{label} refused CapHive's access")
    connection.mark_needs_reconnect!("#{label} refused the test message")
    Result.new(sent: false, message: "#{label} refused the message: CapHive's access was removed. Reconnect to fix this.")
  rescue IntegrationProvider::Transient
    fail_run(run, "#{label} was unavailable")
    connection.record_failure!("#{label} was unavailable")
    Result.new(sent: false, message: "#{label} was unavailable. Try again shortly.")
  rescue IntegrationProvider::Rejected
    # X2 / X5 — the vendor rejected what we sent; the connection itself is fine
    fail_run(run, "#{label} rejected the message")
    Result.new(sent: false, message: "#{label} rejected the message")
  end

  def fail_run(run, message)
    run.update!(status: "failed", error_message: message, finished_at: Time.current)
  end
end
