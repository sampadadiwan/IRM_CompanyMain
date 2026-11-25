# A note on an investor, captured from another system (slack-capture card ④). Worked examples H1, H3,
# E2–E6, E11.
module NoteCapture
  MAX = 10_000

  module_function

  def label = "note"
  def plural = "notes"
  def owner_types = ["Investor"]

  def validate(attrs)
    text = attrs[:text].to_s.strip
    return "Add some text to save as a note." if text.empty? # E6
    return "Notes saved from Slack are limited to 10,000 characters." if text.length > MAX # E4, E5

    nil
  end

  def build(user:, owner:, attrs:, system:, context:)
    note = Note.new(entity_id: owner.entity_id, user:, owner:, tags: system.downcase)
    apply(note, attrs, system:, context:)
  end

  def apply(note, attrs, system:, context:)
    on = attrs[:on] || Time.zone.today
    note.on = on
    note.details = IntegrationCaptureKinds.html(attrs[:text].to_s.strip, IntegrationCaptureKinds.source_line(system, context, on),
                                                context["permalink"])
    note
  end

  def fingerprint(note) = IntegrationCaptureKinds.plain_text_fingerprint(note.details)

  def summary(note, user) = "Note saved · #{note.owner.investor_name} · by #{user.full_name}"

  def saved_message(note)
    "Saved to #{note.owner.investor_name} as a note dated #{I18n.l(note.on, format: :email, locale: :en)}."
  end
end
