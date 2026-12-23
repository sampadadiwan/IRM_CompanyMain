# What a note imported from Granola says (card ⑤): the title, the summary, the owner's private notes when Granola returns
# them, and where it came from. Granola's text is Markdown written elsewhere, so HTML in it is shown as text, only safe
# links stay links, and images are dropped (an image would tell its host the note was opened). Worked examples H2, H8, E5, E17.
class GranolaNoteContent
  MAX_CHARS = 100_000
  LINK_HOST = /(\A|\.)granola\.ai\z/

  # The meeting's page in Granola, or nil when the address isn't an https one on granola.ai (security item 15)
  def self.safe_url(url)
    uri = URI.parse(url.to_s)
    url.to_s if uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(LINK_HOST) && url.to_s.length <= 300
  rescue URI::InvalidURIError
    nil
  end

  def initialize(payload)
    @payload = payload
  end

  # When the meeting was: its calendar time, else when the Granola note was made
  def meeting_at
    at = GranolaMeetingStore.time(@payload.dig("calendar_event", "scheduled_start_time")) || GranolaMeetingStore.time(@payload["created_at"])
    at&.in_time_zone
  end

  def on = (meeting_at || Time.current).to_date
  def private_notes? = private_text.present?

  def html
    title = @payload["title"].to_s.strip.first(200)
    parts = []
    parts << "<h3>#{ERB::Util.html_escape(title)}</h3>" if title.present?
    parts << markdown(@payload["summary_markdown"].presence || @payload["summary_text"])
    parts << "<h4>Private notes</h4>" << markdown(private_text) if private_notes?
    parts << "<p><em>#{source_line}</em></p>"
    parts.join
  end

  private

  def private_text = @payload["private_notes_markdown"].presence || @payload["private_notes_text"].presence

  def source_line
    owner = [@payload.dig("owner", "name").presence, @payload.dig("owner", "email").presence].compact
    who = owner.many? ? "#{owner.first} (#{owner.last})" : owner.first
    text = ERB::Util.html_escape(["From Granola: #{I18n.l(on, format: :email, locale: :en)}", ("meeting owner #{who}" if who)].compact.join(", "))
    url = self.class.safe_url(@payload["web_url"])
    text = %(<a href="#{ERB::Util.html_escape(url)}">#{text}</a>) if url
    "#{text}. Updated from Granola until someone edits it."
  end

  def markdown(text)
    renderer = Redcarpet::Render::HTML.new(escape_html: true, safe_links_only: true, no_images: true, hard_wrap: true)
    Redcarpet::Markdown.new(renderer, autolink: true, no_intra_emphasis: true).render(text.to_s.first(MAX_CHARS))
  end
end
