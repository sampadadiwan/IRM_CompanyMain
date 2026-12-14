# frozen_string_literal: true

# MCP tool: notes the user may see, optionally about one record (add-support-assistant-coverage, card ④; H10,
# E12, X19). Rows come from NotePolicy's scope, which keeps a non-admin's own notes within the firm (E22).
# Text is cut to 300 characters; a reminder shows its date only, never who it emails (H10).
class ListNotesTool < ApplicationMcpTool
  extend McpListToolSupport
  extend McpFixedListSupport

  ontology "list_notes"

  def self.call(server_context:, record_type: nil, record_id: nil, query: {}, sort: nil, limit: nil, aggregate: nil,
                aggregate_field: nil, group_by_field: nil)
    if record_type.present?
      record, message = McpRecordLookup.find(server_context[:user], record_type, record_id)
      return error(message) unless record
    end

    notes = lambda do |user|
      scope = Pundit.policy_scope(user, Note)
      record ? scope.where(owner: record) : scope
    end
    list_response(server_context:, model: Note, query:, sort: sort.presence || "on desc", limit: capped_limit(limit), aggregate:,
                  aggregate_field:, group_by_field:, base: notes, includes: %i[user reminder owner rich_text_details]) do |note|
      # E12 — plain text, at most 300 characters; legacy rows keep their text in the raw column
      text = note.details.to_plain_text.presence || ActionText::Content.new(note[:details].to_s).to_plain_text
      { id: note.id, on: note.on, author: note.user&.full_name, about: note.owner ? "#{note.owner_type} #{note.owner}" : nil,
        text: cut_text(text, 300), reminder_on: note.reminder&.due_date, view_link: "/notes/#{note.id}" }
    end
  end
end
