# frozen_string_literal: true

# Handles MCP (Model Context Protocol) requests from external AI clients (Claude, ChatGPT, Gemini).
# Inherits from ActionController::API (not ApplicationController) to bypass Devise session auth —
# MCP clients authenticate via OAuth bearer tokens, not browser sessions.
#
# Request flow: authenticate_mcp! → enforce_entity_governance! → create (MCP tool execution)
#
# @see McpAuthService for token validation
# @see ApplicationMcpTool for tool base class
class McpController < ActionController::API
  before_action :set_mcp_cors_headers
  before_action :authenticate_mcp!, except: :preflight
  before_action :enforce_entity_governance!, except: :preflight

  # POST /mcp — JSON-RPC messages; GET /mcp — SSE for server-initiated messages (MCP Streamable HTTP)
  def create
    # MCP 2026-07-28 clients (e.g. Claude Code 2.1.296+) open a `subscriptions/listen` stream for
    # list-changed notifications. This server is stateless and never pushes notifications, and the
    # transport would answer with a long-lived SSE body holding a Puma thread per client — so decline
    # it as an unsupported method; clients carry on with plain request/response calls.
    return render_rpc_error(-32_601, "Method not found: subscriptions/listen is not supported (stateless server)") if params[:method] == "subscriptions/listen"

    server = MCP::Server.new(
      name: "caphive-mcp",
      version: "1.0.0",
      tools: authorized_tools,
      server_context: { user: @mcp_user, entity: @mcp_entity }
    )
    # Disable gem-level DNS rebinding protection — nginx already validates Host headers
    # upstream, and the default allowlist only permits loopback addresses, which blocks
    # requests arriving via a production domain (e.g. app.caphive.com, dev.altconnects.com).
    # @see https://github.com/modelcontextprotocol/ruby-sdk StreamableHTTPTransport docs
    transport = MCP::Server::Transports::StreamableHTTPTransport.new(
      server,
      stateless: true,
      dns_rebinding_protection: false
    )
    status, headers, body = transport.handle_request(request)
    # Every response this stateless server supports is a single JSON body. Anything else is a
    # streaming (SSE) body for a feature we don't offer: release it and say so, rather than a 500.
    unless body.is_a?(Array)
      body.close if body.respond_to?(:close)
      return render_rpc_error(-32_601, "Method not found: streaming responses are not supported (stateless server)")
    end

    render json: body.first, status: status, headers: headers
  end

  # OPTIONS /mcp — CORS preflight; auth skipped so browsers can discover OAuth headers freely
  def preflight
    head :ok
  end

  private

  # A JSON-RPC error reply to the current request (HTTP 200, as JSON-RPC errors travel in the body)
  def render_rpc_error(code, message)
    render json: { jsonrpc: "2.0", id: params[:id], error: { code:, message: } }
  end

  # Adds CORS headers so browser-based MCP clients (Claude.ai) can read the WWW-Authenticate
  # header and response body across origins. WWW-Authenticate must be explicitly exposed.
  def set_mcp_cors_headers
    response.set_header('Access-Control-Allow-Origin', request.headers['Origin'] || '*')
    response.set_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
    response.set_header('Access-Control-Allow-Headers', 'Content-Type, Authorization, Mcp-Session-Id')
    response.set_header('Access-Control-Expose-Headers', 'WWW-Authenticate, Mcp-Session-Id')
    response.set_header('Access-Control-Allow-Credentials', 'true')
  end

  # Extracts and validates the OAuth bearer token from the Authorization header.
  # Sets @mcp_user and @mcp_entity for use by governance checks and tool execution.
  # Returns 401 with WWW-Authenticate header on failure (triggers MCP client OAuth discovery).
  def authenticate_mcp!
    token = request.headers['Authorization']&.sub(/^Bearer /i, '')
    # L2 — Doorkeeper now stores tokens hashed and rewrites a still-plaintext row the first time it
    # is presented (hash_token_secrets fallback: :plain). GET /mcp runs on the replica, where that
    # write would raise, so the lookup always uses the primary (as the mail add-in API does).
    result = ActiveRecord::Base.connected_to(role: :writing) { McpAuthService.authenticate(token) }
    @mcp_user = result.user
    @mcp_entity = result.entity
    @mcp_token = result.doorkeeper_token
    # B4-5: a token issued for one entity is refused while its user is in another (an advisor who
    # switched persona after authorising the client). Governance is judged on the token's entity
    # but the tools read data as the user's current entity, so the two must agree. The client gets
    # the usual 401 + WWW-Authenticate and re-authorises. Tokens with no entity follow the user, as
    # before. The mail add-in API applies the same rule.
    # Worked examples B4-5, B4-5-H — openspec/changes/fix-tenant-isolation-batch2/report.md#verification
    raise McpAuthService::AuthenticationError, "This token was issued for another organisation. Re-authorise the client." if @mcp_token.entity_id.present? && @mcp_entity.id != @mcp_user.entity_id

    # H12-X — a mail add-in token (Outlook task pane / Gmail add-on) is for the mail API only.
    # It is minted without a consent screen naming an MCP client, so honouring it here would turn
    # a leaked add-in token into read access to everything the user's MCP tools can see.
    # docs/security/security_review_2026_10.md "H12 — Gmail add-in sign-in", fix 3.
    raise McpAuthService::AuthenticationError, "Mail add-in tokens cannot be used for MCP. Authorise an MCP client instead." if MailAddinToken.issued?(@mcp_token)
  rescue McpAuthService::AuthenticationError => e
    # M11 S1m / E12 — invalid, expired, deactivated, another firm's or a mail add-in token; a request with no
    # token at all is a client that has not signed in yet and records nothing (E13)
    reason = SecurityEvents.bearer_failure_reason(e.message)
    SecurityEvents.record("sign_in.failed", user: @mcp_user, actor: nil, door: "oauth", outcome: :failure, request:, details: { reason: }) if reason
    # Include resource_metadata so MCP clients (Claude.ai etc.) can discover the OAuth server via RFC 9728
    resource_metadata_url = "#{request.base_url}/.well-known/oauth-protected-resource"
    response.set_header('WWW-Authenticate', %(Bearer realm="#{request.base_url}", resource_metadata="#{resource_metadata_url}"))
    render json: { error: e.message }, status: :unauthorized
  end

  # Enforces MCP governance before allowing tool execution — the four levels live in McpGovernance,
  # shared with the Support Assistant (openspec/changes/add-support-assistant, card ②). The codes and
  # texts below are what clients have always received (E39).
  # @return [void] renders JSON-RPC error (codes -32000 to -32003) and halts on denial
  def enforce_entity_governance!
    application = @mcp_token&.application
    reason = McpGovernance.check(user: @mcp_user, entity: @mcp_entity, application: application)
    return if reason == :ok

    code, message = if reason == :client_not_allowed
                      # M2-4 — named by its kind from the redirect URI, not its self-chosen name
                      [-32_003, "This AI client (#{McpClientRegistry.label_for(application)}) is not authorized for your organization."]
                    else
                      McpGovernance::ERRORS.fetch(reason)
                    end
    render json: { jsonrpc: "2.0", id: nil, error: { code:, message: } }, status: :forbidden
  end

  # @return [Array<Class>] MCP tool classes accessible by the current user (one list, McpToolRegistry)
  def authorized_tools
    McpToolRegistry.for(@mcp_user)
  end
end
