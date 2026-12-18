# frozen_string_literal: true

# The tools Jarvis may run for one user: the fixed read list (config/jarvis_tools.yml) intersected with the MCP tools this
# user is offered today (McpToolBridge.tools_for, which is McpToolRegistry.for(user): the same area and role gates as
# /mcp). A name that is in neither is simply absent: tool names from the model are looked up in the returned hash, never
# constantized (X11).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (D4)
module JarvisToolAllowlist
  CONFIG = Rails.root.join("app/packs/ai/jarvis/config/jarvis_tools.yml")

  module_function

  # @return [Array<String>] the names on the read list
  def names
    @names ||= YAML.safe_load_file(CONFIG).fetch("tools").freeze
  end

  # @param user [User]
  # @param entity [Entity]
  # @param recorder [#call, nil] called by the bridge after each call (tool:, summary:, outcome:, reason:)
  # @return [Hash{String => McpToolBridge::Tool}]
  def tools_for(user:, entity:, recorder: nil)
    McpToolBridge.tools_for(user: user, entity: entity, recorder: recorder)
                 .select { |tool| names.include?(tool.name) }
                 .index_by(&:name)
  end
end
