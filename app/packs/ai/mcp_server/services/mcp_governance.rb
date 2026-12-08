# frozen_string_literal: true

# The four switches that decide whether a user may use the MCP tools at all: one copy shared by the
# /mcp endpoint (McpController, external AI clients) and the Support Assistant (SupportAgentPolicy),
# so the two can never drift apart.
#
#   Level 1: CapHive admin gate — entity.permissions.enable_mcp? (bitflag, /admin/entities)
#   Level 2: Entity admin gate — entity_setting.mcp_enabled? (/entities/edit)
#   Level 3: Role allowlist    — entity_setting.mcp_allowed_roles_list
#   Level 4: Client allowlist  — entity_setting.mcp_allowed_clients_list (optional), for external
#                                clients only: the in-app chat has no OAuth client and passes NO_CLIENT
#
# @see openspec/changes/add-support-assistant/design.md (card ② Gate)
module McpGovernance
  # Reason → [JSON-RPC code, message] as McpController has always answered them (E39: unchanged text).
  ERRORS = {
    mcp_off: [-32_000, "MCP is not available for this organization. Contact CapHive to enable AI client integration."],
    mcp_not_enabled: [-32_001, "MCP is not enabled for this organization. Contact your administrator to enable AI client integration."],
    role_not_allowed: [-32_002, "Your role does not have MCP access. Contact your administrator to update allowed roles."]
  }.freeze

  # The in-app Support Assistant: no OAuth client, so the client allowlist does not apply. Distinct from
  # nil, which is an external token without an application (refused when an allowlist is set, as before).
  NO_CLIENT = :no_client

  module_function

  # @param user [User]
  # @param entity [Entity] the entity whose settings govern the call
  # @param application [Doorkeeper::Application, nil, NO_CLIENT] the token's OAuth client; NO_CLIENT in-app
  # @return [Symbol] :ok, :mcp_off, :mcp_not_enabled, :role_not_allowed or :client_not_allowed
  def check(user:, entity:, application: NO_CLIENT)
    # Level 1 — X3: CapHive has not switched AI client integration on for the firm
    return :mcp_off unless entity&.permissions&.enable_mcp?

    # Level 2 — X4: the firm's own admin has not turned it on
    setting = entity.entity_setting
    return :mcp_not_enabled unless setting&.mcp_enabled?

    # Level 3 — X5: the user's role is not on the firm's allowed list
    # has_cached_role? reads the user's already-loaded roles (one load per request) instead of a SQL query per
    # allowed role; with no resource it matches exactly the global roles has_role?(role) queried for.
    return :role_not_allowed unless setting.mcp_allowed_roles_list.any? { |role| user.has_cached_role?(role) }

    # Level 4 — external clients only (the chat passes NO_CLIENT)
    return :client_not_allowed if application_refused?(setting, application)

    :ok
  end

  # @return [Boolean] true when the check passes
  def allowed?(user:, entity:, application: NO_CLIENT)
    check(user:, entity:, application:) == :ok
  end

  # The client allowlist applies only when the firm set one and an external client is calling.
  def application_refused?(setting, application)
    return false if application == NO_CLIENT

    allowed_clients = setting.mcp_allowed_clients_list
    # M2-4 — the client kind comes from where its codes are sent, not its self-chosen name (McpClientRegistry)
    allowed_clients.present? && !McpClientRegistry.allowed?(application, allowed_clients)
  end
end
