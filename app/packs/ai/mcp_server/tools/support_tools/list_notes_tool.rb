# frozen_string_literal: true

# MCP tool: notes the user may see, optionally about one record (add-support-assistant-coverage, card ④; H10,
# E12, X19). Rows come from NotePolicy's scope, which keeps a non-admin's own notes within the firm (E22).
# Text is cut to 300 characters; a reminder shows its date only, never who it emails (H10).
#
# About a record it includes what is filed under it (RecordFamily): what was said to an investor about a deal is noted on its row in that deal.
class ListNotesTool < ApplicationMcpTool
  extend McpListToolSupport
  extend McpFixedListSupport
  extend McpRecordRows

  ontology "list_notes"

  def self.call(server_context:, record_type: nil, record_id: nil, include_related: true, words: nil, author: nil, investors_without_note: false,
                query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    user = server_context[:user]
    # The client's filters are checked before anything is searched with them
    problem = validation_error(query:, sort:, aggregate:, aggregate_field:, group_by_field:)
    return error(problem) if problem

    family, message = family_for(user, record_type, record_id, include_related)
    return error(message) if message
    return without_note(user, family) if investors_without_note && !user.curr_role_investor?

    notes = Pundit.policy_scope(user, Note)
    notes = family.filed(notes) if family
    notes, message = of_person(user, notes, author, :user_id)
    notes, message = holding_words(notes, words, query) unless message
    return error(message) if message

    names = nil
    response = list_response(server_context:, model: Note, query:, sort: sort.presence || "on desc", limit: capped_limit(limit), aggregate:, aggregate_field:, group_by_field:,
                             base: ->(_user) { notes }, includes: %i[user reminder rich_text_details], prepare: ->(rows) { names = RecordNames.new(rows, known: family&.record) }) { |note| row(note, names) }
    with_note(with_none_said(response, (none_words(family) if family)), InvestorsWithoutNote.limited_to(user), family&.part_note)
  end

  def self.row(note, names)
    # E12 — plain text, at most 300 characters; legacy rows keep their text in the raw column
    text = note.details.to_plain_text.presence || ActionText::Content.new(note[:details].to_s).to_plain_text
    { id: note.id, on: note.on, author: note.user&.full_name, **names.for(note), text: cut_text(text, 300), reminder_on: note.reminder&.due_date, view_link: "/notes/#{note.id}" }
  end

  def self.none_words(family)
    "No note that matches is recorded on #{family.looked_on}. That means nothing is written down, not that nobody spoke."
  end

  def self.without_note(user, family)
    return error("investors_without_note needs the fund: record_type \"Fund\" and its record_id.") unless family&.record.is_a?(Fund)

    json(InvestorsWithoutNote.new(user:, fund: family.record).call)
  end
end
