# Slack without Slack (design D16): signs in instantly with a canned grant, revokes nothing, and —
# from phase 3 — renders each message it would post onto the run instead of sending it. Never makes
# a network call, so it runs in any environment for any entity (rake integrations:simulate:*).
# Worked examples H20, E44–E46.
class SlackSimulator < SlackProvider
  CHANNEL = "#simulated".freeze

  def simulator? = true
  def configured? = true

  def exchange_code(code: nil)
    Grant.new(
      credentials: { "access_token" => "simulated", "webhook_url" => nil },
      expires_at: nil,
      external_account_id: "TSIMULATED/CSIMULATED",
      external_account_name: "Simulated workspace",
      name: "Slack · #{CHANNEL} (simulated)",
      settings: { "simulated" => true, "granted_scopes" => SCOPES, "channel" => CHANNEL,
                  "channel_id" => "CSIMULATED", "team_id" => "TSIMULATED" }
    )
  end

  def revoke(_connection) = true
end
