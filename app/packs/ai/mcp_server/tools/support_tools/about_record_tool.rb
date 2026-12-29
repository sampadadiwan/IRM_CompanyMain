# frozen_string_literal: true

# MCP tool: one record at a glance: its notes, tasks, meetings, dates, promises and documents, with those of everything under it (AboutRecord).
# Surface generated from the `about_record` ontology.
class AboutRecordTool < ApplicationMcpTool
  ontology "about_record"

  # The firm's own notes and tasks: never an investor, nor an advisor acting as one
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, record_type:, record_id:, from: nil, to: nil, sections: nil)
    user = server_context[:user]
    return error("This is for the firm's own team.") if user.curr_role_investor?

    record, message = McpRecordLookup.find(user, record_type, record_id)
    return error(message) unless record

    result = AboutRecord.new(user:, record:, from:, to:, sections:).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
