# frozen_string_literal: true

# A new note on a record, or one of the user's own, as the New Note form saves one
class JarvisCreateNote < JarvisAction
  KEY = "create_note"
  LABEL = "Add a note"
  ABOUT = "a note on a record, or the user's own note."
  FIELDS = [
    Field.new(name: "details", type: "text", label: "Note", about: "the note, in the user's words", required: true),
    Field.new(name: "on", type: "date", label: "Date", about: "when it happened, YYYY-MM-DD, only if the user said so. Otherwise it is today"),
    Field.new(name: "record_type", type: "list", label: "Kind of record", about: "with record_id, the record it is on", in: QuickCaptureOwner::ATTACHABLE_TYPES),
    Field.new(name: "record_id", type: "id", label: "Record", about: "that record's id from a lookup")
  ].freeze

  def problem
    return "Say both record_type and record_id, or neither." if inputs["record_type"].present? != inputs["record_id"].present?
    return about_problem if about_problem
    return "You can't add notes#{" to #{about_record}" if about_record}." unless policy_allows?(note, :create?)

    errors_of(note)
  end

  def preview
    { "icon" => "note", "tone" => "blue", "title" => about_record ? "Add a note to #{about_record}" : "Add a note of your own",
      "desc" => "\"#{inputs['details']}\", dated #{inputs['on'] ? day(inputs['on']) : 'today'}",
      "sources" => [source("Text", HEARD), (source(about_record.to_s, LOOKED_UP) if about_record)].compact }
  end

  def apply = save!(note)

  private

  # Dated today unless said otherwise, as the New Note form is
  def note
    @note ||= Note.new(entity_id: user.entity_id, user:, owner: about_record || user, details: html(inputs["details"]), on: inputs["on"] || Time.zone.today)
  end
end
