# frozen_string_literal: true

# Answers one question for the MCP gate: is this area of CapHive open to this user right now?
#
# Each MCP lookup names an area in its ontology file; config/mcp_areas.yml says which existing switch
# opens each area — the user's module access, firm features, or a firm agent switch — the same switches
# the sidebar and the policies read for that area's screens. McpToolRegistry.for keeps a lookup only
# when its area is open (H2–H5, E1–E6), and McpRecordLookup refuses a record type whose area is closed
# (X23).
#
# Nothing here queries: the flags are bitflag columns already loaded on the user and their entity.
#
# @see openspec/changes/add-support-assistant-coverage/design.md (card ② Area switches)
module McpAreas
  class UnknownArea < StandardError; end
  class UnknownFlag < StandardError; end

  CONFIG_PATH = Rails.root.join("app/packs/ai/mcp_server/config/mcp_areas.yml")
  # The area every lookup with no switch belongs to (notifications, history, tasks, templates)
  UNGATED = "none"

  module_function

  # @param user [User]
  # @param area [String] a key of mcp_areas.yml
  # @return [Boolean]
  def open?(user, area)
    spec = config.fetch(area.to_s) { raise UnknownArea, "No MCP area #{area.inspect} in #{CONFIG_PATH.basename}" }
    # H5 — an ungated area is always open
    return true if spec.empty?

    # E2, E5 — module access: the user's own bit AND the firm's (an advisor's grant decides theirs)
    return false if spec["user_flag"] && !user.public_send(spec["user_flag"])

    entity = user.entity
    # E1, E3, E4 — firm features that must all be on
    return false if Array(spec["entity_flags"]).any? { |flag| !entity&.permissions&.public_send("#{flag}?") }
    # H4 — a firm agent switch (side letters)
    return false if spec["support_agent_flag"] && !entity&.support_agents&.public_send("#{spec['support_agent_flag']}?")

    true
  end

  # @return [Array<String>] every area name
  def names
    config.keys
  end

  # X3 — every flag the file names must be a real bitflag key, so `open?` only ever sends a name from
  # these lists (never one from a request) and a typo fails at boot instead of silently gating.
  #
  # @return [true]
  # @raise [UnknownFlag] naming the area and the flag
  def validate!(areas = config)
    user_flags = User.permissions.keys.map(&:to_s)
    entity_flags = Entity.permissions.keys.map(&:to_s)
    agent_flags = Entity.support_agents.keys.map(&:to_s)

    areas.each do |area, spec|
      check = lambda do |flag, allowed, kind|
        raise UnknownFlag, "MCP area #{area}: #{kind} #{flag.inspect} is not a known flag" unless allowed.include?(flag.to_s)
      end
      check.call(spec["user_flag"], user_flags, "user_flag") if spec["user_flag"]
      Array(spec["entity_flags"]).each { |flag| check.call(flag, entity_flags, "entity_flag") }
      check.call(spec["support_agent_flag"], agent_flags, "support_agent_flag") if spec["support_agent_flag"]
    end
    true
  end

  # Re-read in development so editing the YAML takes effect without a restart, like McpOntology.
  # @return [Hash{String => Hash}]
  def config
    return load_config if Rails.env.development?

    @config ||= load_config
  end

  def load_config
    YAML.safe_load_file(CONFIG_PATH).transform_values { |spec| spec || {} }
  end
end
