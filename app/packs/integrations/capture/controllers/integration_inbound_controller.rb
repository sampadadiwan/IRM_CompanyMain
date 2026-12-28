# POST /integrations/inbound/:provider — requests another system signs and sends to CapHive (Slack's
# shortcut, slash command and modal). slack-capture card ①, D1.
# Sessionless: no sign-in, no cookies, no CSRF. Excluded from verify_authorized: provider-signed;
# authorized per record as the matched user (slack-capture D1) — see IntegrationCaptureFiler and
# IntegrationOwnerPicker. Worked examples X1, X2, X14, X16.
# slack-firm-owned-app ④ (D3, D4): at /integrations/inbound/slack/:token the token names the firm's own Slack
# app, whose Signing Secret alone is tried; the request then only reaches that firm's connections. Without a
# token only the simulated app's signature is accepted. Worked examples H5, E9, E10, X8–X11.
class IntegrationInboundController < ActionController::API
  def create
    provider = IntegrationProviders.fetch(params[:provider])
    return head(:not_found) unless provider.respond_to?(:verify_inbound!) && provider.capture?

    slack_app = firm_app(provider)
    return head(:not_found) if params[:token].present? && slack_app.nil? # E9, X10 — nothing logged against any firm
    # E10 — every request at a firm's address counts, so a burst of bad signatures is cut off too
    return head(:too_many_requests) if slack_app && !IntegrationInboundRateLimit.allow?("#{provider.key}_app", slack_app.id)

    # X1, X2, X16 — before any param is used
    simulated = slack_app ? provider.verify_inbound!(request, slack_app:) : provider.verify_inbound!(request)
    inbound = provider.parse_inbound(request, simulated:)
    inbound = inbound.with(entity_id: slack_app.entity_id, app_account_key: slack_app.team_id) if slack_app
    return head(:too_many_requests) unless IntegrationInboundRateLimit.allow?(provider.key, inbound.account_key) # X14

    status, body = provider.render(IntegrationCapture.call(provider, inbound), inbound)
    render json: body, status:
  rescue IntegrationProviders::Unknown
    head :not_found
  rescue IntegrationProvider::InboundInvalid => e
    Rails.logger.info("[integrations] inbound refused provider=#{params[:provider].to_s.first(30)} token=#{params[:token].to_s.first(4)} " \
                      "reason=#{e.message.truncate(60)} ip=#{request.remote_ip}")
    head :unauthorized
  rescue StandardError => e
    Rails.logger.error("[integrations] inbound error provider=#{params[:provider].to_s.first(30)} #{e.class}: #{e.message.truncate(200)}")
    ExceptionNotifier.notify_exception(e) if defined?(ExceptionNotifier)
    render json: { response_type: "ephemeral", text: IntegrationCaptureMessages.text(:failed) }, status: :ok
  end

  private

  # The firm's own app named by the address (connectors that use one: Slack)
  def firm_app(provider)
    return nil if params[:token].blank? || !provider.try(:firm_app?)

    SlackApp.by_token(params[:token])
  end
end
