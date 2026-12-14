# POST /integrations/plaid/webhook — Plaid's messages about a bank login (openspec/changes/plaid-bank-feed, design ③, D3).
# Sessionless, like the push endpoint: the credential is Plaid's signature (PlaidWebhookVerifier). The body is read only
# for its item id and type; nothing in it is trusted beyond starting a read through IntegrationPush.nudge! (which reads
# from Plaid with the connection's own token) or marking the connection for reconnecting.
# - H6 SYNC_UPDATES_AVAILABLE (and every other message type) → 202 and a read within a minute (nudge, debounced, E17);
#   an ITEM ERROR / PENDING_EXPIRATION message's read records the refusal or the consent date itself
# - E18 an unknown item: 200 and nothing (Plaid retries anything but 2xx; a dropped item should not keep coming back)
# - E19 paused / switched off / not connected: 200 {"status":"not_syncing"} and no read (not 409: Plaid would retry it
#   for a day — design "Changed during the build")
# - X6 no / bad signature, X7 changed body, X8 replayed → 401, nothing happens
# - S5 more than 60 messages a minute for one bank login → 429 before any signature check (security item 10: each
#   check may fetch a key from Plaid, so a flood of forged messages must not turn into a flood of calls to Plaid)
class PlaidWebhooksController < ActionController::API
  MAX_BODY = 64.kilobytes

  def create
    body = request.raw_post.to_s
    return head(:payload_too_large) if body.bytesize > MAX_BODY

    message = JSON.parse(body)
    connection = IntegrationConnection.not_disconnected.find_by(provider: "plaid", inbound_account_key: message["item_id"].to_s.first(100))
    # E19 — nothing to verify against: acknowledge and drop
    return head(:ok) unless connection
    # S5 — counted per bank login before verifying, so forged messages are bounded too
    return head(:too_many_requests) unless IntegrationInboundRateLimit.allow?("plaid", connection.inbound_account_key)
    # X6–X8 — the signature is checked with the connection's own Plaid (or the mock, for a simulated one)
    return refuse(connection) unless PlaidWebhookVerifier.new(connection).valid?(request.headers["Plaid-Verification"], body)

    reason = not_syncing(connection)
    return render(json: { status: "not_syncing", reason: }, status: :ok) if reason

    note(connection, message)
    render json: { status: IntegrationPush.nudge!(connection) == :now ? "syncing" : "queued" }, status: :accepted
  rescue JSON::ParserError
    head :bad_request
  end

  private

  # A read is the answer to every accepted message — it brings new rows and records refusals / consent dates itself
  def note(connection, message)
    Rails.logger.info("[plaid] webhook connection=#{connection.id} #{message['webhook_type'].to_s.first(30)}/#{message['webhook_code'].to_s.first(40)}")
  end

  # E19 — the same reasons the push endpoint gives (IntegrationPushController#not_syncing)
  def not_syncing(connection)
    return "Integrations switched off" unless connection.entity.permissions.enable_integrations? && connection.provider_enabled?
    return "Paused" if connection.paused?

    "Not connected" unless connection.deliverable?
  end

  def refuse(connection)
    Rails.logger.info("[plaid] webhook refused connection=#{connection.id} ip=#{request.remote_ip}")
    head :unauthorized
  end
end
