# POST /integrations/inbound/:provider — requests another system signs and sends to CapHive (Slack's
# shortcut, slash command and modal). slack-capture card ①, D1.
# Sessionless: no sign-in, no cookies, no CSRF. Excluded from verify_authorized: provider-signed;
# authorized per record as the matched user (slack-capture D1) — see IntegrationCaptureFiler and
# IntegrationOwnerPicker. Worked examples X1, X2, X14, X16.
class IntegrationInboundController < ActionController::API
  def create
    provider = IntegrationProviders.fetch(params[:provider])
    return head(:not_found) unless provider.respond_to?(:verify_inbound!) && provider.capture?

    simulated = provider.verify_inbound!(request) # X1, X2, X16 — before any param is used
    inbound = provider.parse_inbound(request, simulated:)
    return head(:too_many_requests) unless IntegrationInboundRateLimit.allow?(provider.key, inbound.account_key) # X14

    status, body = provider.render(IntegrationCapture.call(provider, inbound), inbound)
    render json: body, status:
  rescue IntegrationProviders::Unknown
    head :not_found
  rescue IntegrationProvider::InboundInvalid => e
    Rails.logger.info("[integrations] inbound refused provider=#{params[:provider].to_s.first(30)} reason=#{e.message.truncate(60)} ip=#{request.remote_ip}")
    head :unauthorized
  rescue StandardError => e
    Rails.logger.error("[integrations] inbound error provider=#{params[:provider].to_s.first(30)} #{e.class}: #{e.message.truncate(200)}")
    ExceptionNotifier.notify_exception(e) if defined?(ExceptionNotifier)
    render json: { response_type: "ephemeral", text: IntegrationCaptureMessages.text(:failed) }, status: :ok
  end
end
