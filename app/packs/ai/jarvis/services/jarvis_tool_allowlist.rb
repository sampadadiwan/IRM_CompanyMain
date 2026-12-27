# frozen_string_literal: true

# The tools Jarvis may run for one user: the fixed read list (config/jarvis_tools.yml) intersected with the MCP tools this
# user is offered today (McpToolBridge.tools_for, which is McpToolRegistry.for(user): the same area and role gates as
# /mcp). A name that is in neither is simply absent: tool names from the model are looked up in the returned hash, never
# constantized (X11).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (D4)
module JarvisToolAllowlist
  CONFIG = Rails.root.join("app/packs/ai/jarvis/config/jarvis_tools.yml")

  # The distribution tools that lead to a change
  DISTRIBUTION_CHANGES = %w[distribution_options propose_distribution_action propose_new_distribution].freeze

  module_function

  # @return [Array<String>] the names on the read list
  def names
    @names ||= (config.fetch("tools") + jarvis_names + outbox_names + distribution_names + plan_names).freeze
  end

  # The lookups Jarvis answers itself (JarvisLookupTools), listed in the same file
  def jarvis_names
    config.fetch("jarvis_tools")
  end

  # Outbox tools (`category: outbox`): listed here so they are on the read list, but only offered to a firm with the outbox on (tools_for)
  def outbox_names
    config.fetch("outbox_tools", []).select { |entry| entry["category"] == "outbox" }.pluck("name")
  end

  # Managing distributions: on the read list, but only offered where DistributionActionProposalPolicy allows it (tools_for)
  def distribution_names
    config.fetch("distribution_tools", [])
  end

  # Making changes through an approved plan: on the read list, but only offered where JarvisPlanPolicy allows it (tools_for)
  def plan_names
    config.fetch("plan_tools", [])
  end

  def config
    @config ||= YAML.safe_load_file(CONFIG)
  end

  # @param user [User]
  # @param entity [Entity]
  # @param recorder [#call, nil] called by the bridge after each call (tool:, summary:, outcome:, reason:)
  # @param session [JarvisSession, nil] the sitting (the briefing needs the user's earlier ones)
  # @return [Hash{String => McpToolBridge::Tool, JarvisLookupTools::Tool, JarvisExplainTool::Tool, JarvisBriefingTool::Tool, JarvisOutboxTools::Tool}]
  def tools_for(user:, entity:, recorder: nil, session: nil)
    offered = McpToolBridge.tools_for(user: user, entity: entity, recorder: recorder)
    mcp = offered.select { |tool| names.include?(tool.name) }.index_by(&:name)
    own = JarvisLookupTools.for(user: user, session: session || JarvisSession.new(created_at: Time.current)).slice(*jarvis_names)
    # The outbox's own switch, and the one for making changes (JarvisChanges): with either off the four tools are simply absent, so they are neither declared nor run (E250, X226)
    outbox = entity&.permissions&.enable_agent_outbox? && JarvisChanges.on?(entity) ? JarvisOutboxTools.for(user: user, session: session || JarvisSession.new(created_at: Time.current)) : {}
    briefing = JarvisBriefingTool.for(user: user, session: session || JarvisSession.new(created_at: Time.current))
    # The one "why" lookup: it answers through lookups that are not on the read list themselves, and only those this user is offered
    explain = JarvisExplainTool.for(user: user, entity: entity, session: session || JarvisSession.new(created_at: Time.current), offered: offered.map(&:name))
    # The one loan lookup, built the same way. Without a session the declarations are being built, and only then is it asked whether there is a loan
    loans = JarvisLoansTool.for(user: user, entity: entity, session: session, offered: offered.map(&:name))
    # A user the policy refuses gets none of the five, so they are neither declared nor run; where changes are switched off, only the questions
    policy = DistributionActionProposalPolicy.new(user, DistributionActionProposal)
    mcp = mcp.except(*distribution_names) unless policy.index?
    distributions = policy.index? ? JarvisDistributionTools.for(user: user, session: session || JarvisSession.new(created_at: Time.current)) : {}
    distributions = distributions.except(*DISTRIBUTION_CHANGES) unless policy.create?
    plans = JarvisPlanPolicy.new(user, JarvisPlan).create? ? JarvisPlanTools.for(user: user, session: session || JarvisSession.new(created_at: Time.current)) : {}
    mcp.merge(own).merge(explain).merge(loans).merge(briefing).merge(outbox).merge(distributions).merge(plans)
  end
end
