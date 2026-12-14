# The record types a capture can create (slack-capture card ④, D5): note, task and calendar event, all
# on an investor. A new type is one more entry with the same contract; the pipeline doesn't change.
module IntegrationCaptureKinds
  CATALOGUE = { "note" => "NoteCapture", "task" => "TaskCapture", "event" => "EventCapture" }.freeze

  module_function

  def keys = CATALOGUE.keys

  def fetch(key)
    { "NoteCapture" => NoteCapture, "TaskCapture" => TaskCapture, "EventCapture" => EventCapture }[CATALOGUE[key.to_s]]
  end

  # Shared by the kinds: the plain text, the "Saved from …" line, escaped into rich text (D8)
  def html(text, source_line, permalink)
    paragraphs = text.to_s.split(/\n{2,}/).map { |p| "<p>#{ERB::Util.html_escape(p).gsub("\n", '<br>')}</p>" }
    line = ERB::Util.html_escape(source_line)
    line = %(<a href="#{ERB::Util.html_escape(permalink)}">#{line}</a>) if permalink.present?
    (paragraphs + ["<p><em>#{line}</em></p>"]).join
  end

  def source_line(system, context, on)
    parts = [context["place"].presence, ("posted by #{context['poster']}" if context["poster"].present?),
             I18n.l(on || Time.zone.today, format: :email, locale: :en)].compact
    "Saved from #{system}: #{parts.join(', ')}"
  end

  def plain_text_fingerprint(rich_text)
    Digest::SHA256.hexdigest(rich_text.to_plain_text.to_s.strip)
  end
end
