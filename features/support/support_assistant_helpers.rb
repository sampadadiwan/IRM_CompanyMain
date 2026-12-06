# frozen_string_literal: true

# add-support-assistant — the Customer Support chat is now the Support Assistant, behind the gate
# (SupportAgentPolicy#support_assistant?): the firm's Support Assistant permission and the MCP switches.
# Features written before it set up a working Customer Support chat, so their setup steps switch the
# gate on with this helper; features/ai/support_assistant/gate.feature tests each switch off.
module SupportAssistantHelpers
  # Turns on every switch the Support Assistant needs for a firm: CapHive's two permissions (MCP and
  # Support Assistant), the firm's own MCP switch, and the allowed roles.
  #
  # @param entity [Entity]
  # @param roles [Array<String>] roles allowed to use the MCP tools (the firm's list)
  def enable_support_assistant!(entity, roles: %w[employee company_admin])
    entity.permissions.set(:enable_mcp)
    entity.permissions.set(:enable_support_assistant)
    entity.save!(validate: false)
    setting = entity.entity_setting || entity.build_entity_setting
    setting.mcp_allowed_roles_list = roles
    setting.mcp_enabled = true
    setting.save!
  end
end

World(SupportAssistantHelpers)
