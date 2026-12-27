# frozen_string_literal: true

# Adds words to the end of a note. What is already written always stays: replacing a long note by voice would be a deletion.
class JarvisUpdateNote < JarvisAction
  KEY = "update_note"
  LABEL = "Add to a note"
  ABOUT = "adds text to the end of a note. What is written stays; it can't be replaced."
  FIELDS = [
    Field.new(name: "note_id", type: "id", label: "Note", about: "the note's id from list_notes", required: true),
    Field.new(name: "add_text", type: "text", label: "Text to add", about: "only the new words", required: true)
  ].freeze

  def problem
    return "That note was not found, or you can't open it." unless note

    "You can't change that note." unless policy_allows?(note, :update?)
  end

  def preview
    { "icon" => "note", "tone" => "blue", "title" => "Add to a note#{" on #{note.owner}" if note.owner && note.owner != user}",
      "desc" => "\"#{inputs['add_text']}\" is added after \"#{text.truncate(80)}\"",
      "sources" => [source("Text", HEARD), source("Note", LOOKED_UP)] }
  end

  def apply
    # Notes from before rich text keep their words in the old column, as HTML someone typed: kept as formatting, made safe
    written = note.details.body.present? ? note.details.body.to_html : SafeHtml.rich_text(note[:details])
    note.details = "#{written}#{html(inputs['add_text'])}"
    save!(note)
  end

  def figures = { "text" => note && text }

  def subject = "Note:#{inputs['note_id']}"

  private

  def note = defined?(@note) ? @note : (@note = Pundit.policy_scope!(user, Note).find_by(id: inputs["note_id"]))

  def text = (note.details.to_plain_text.presence || ActionText::Content.new(note[:details].to_s).to_plain_text).squish
end
