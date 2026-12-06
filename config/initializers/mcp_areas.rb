# frozen_string_literal: true

# X3 — every switch named in app/packs/ai/mcp_server/config/mcp_areas.yml must be a real bitflag, or the app
# does not boot: a misspelt flag would otherwise close (or open) a whole area of MCP lookups for every firm.
# Reads only the flag definitions on User and Entity — no database access.
# @see openspec/changes/add-support-assistant-coverage/design.md (card ② Area switches)
Rails.application.config.after_initialize do
  McpAreas.validate!
end
