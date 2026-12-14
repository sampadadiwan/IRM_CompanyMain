# Serialises events as an iCalendar (RFC 5545) VCALENDAR - the .ics download on an event, the
# calendar export of the visible period, and the attachment on invitation / reminder emails.
class EventIcs
  PRODID = "-//CapHive//Events//EN".freeze
  # TEXT values escape backslash, semicolon and comma, and encode newlines as \n (RFC 5545 3.3.11)
  ICS_ESCAPES = { "\\" => "\\\\", ";" => "\\;", "," => "\\,", "\n" => "\\n" }.freeze

  # @param deadlines [Array<FundDeadlines::Deadline>] written as all-day entries
  # @param name [String, nil] calendar name shown by the subscribing app (X-WR-CALNAME)
  # @param url_for [Proc, nil] an Event or a FundDeadlines::Deadline -> absolute URL (each entry's URL)
  def initialize(events, deadlines: [], name: nil, url_for: nil, host: ENV.fetch("BASE_URL", "caphive.com"))
    @events = events
    @deadlines = deadlines
    @name = name
    @url_for = url_for
    @host = host.to_s.sub(%r{\Ahttps?://}, "").split("/").first
  end

  def to_s
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:#{PRODID}", "CALSCALE:GREGORIAN", "METHOD:PUBLISH"]
    lines.push("X-WR-CALNAME:#{escape(@name)}", "NAME:#{escape(@name)}") if @name
    @events.each { |event| lines.concat(vevent(event)) }
    @deadlines.each { |deadline| lines.concat(deadline_vevent(deadline)) }
    lines << "END:VCALENDAR"
    lines.map { |line| fold(line) }.join("\r\n") << "\r\n"
  end

  private

  def vevent(event)
    lines = ["BEGIN:VEVENT", "UID:event-#{event.id}@#{@host}", "DTSTAMP:#{utc(event.updated_at || Time.zone.now)}"]
    if event.all_day
      lines << "DTSTART;VALUE=DATE:#{event.start_time.to_date.strftime('%Y%m%d')}"
      # DTEND is exclusive for all-day events
      lines << "DTEND;VALUE=DATE:#{(event.end_time.to_date + 1).strftime('%Y%m%d')}"
    else
      lines << "DTSTART:#{utc(event.start_time)}"
      lines << "DTEND:#{utc(event.end_time)}"
    end
    lines << "SUMMARY:#{escape(event.title)}"
    lines << "DESCRIPTION:#{escape(event.description)}" if event.description.present?
    lines << "URL:#{@url_for.call(event)}" if @url_for
    if event.reminder_minutes
      lines.push("BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:#{escape(event.title)}",
                 "TRIGGER:-PT#{event.reminder_minutes}M", "END:VALARM")
    end
    lines << "END:VEVENT"
  end

  # A fund deadline as a read-only all-day entry
  def deadline_vevent(deadline)
    lines = ["BEGIN:VEVENT", "UID:#{deadline.key}@#{@host}",
             "DTSTAMP:#{utc(deadline.record.updated_at || Time.zone.now)}",
             "DTSTART;VALUE=DATE:#{deadline.date.strftime('%Y%m%d')}",
             "DTEND;VALUE=DATE:#{(deadline.date + 1).strftime('%Y%m%d')}",
             "SUMMARY:#{escape([deadline.title, deadline.fund&.name, deadline.detail].compact.join(' · '))}",
             "TRANSP:TRANSPARENT"]
    lines << "URL:#{@url_for.call(deadline)}" if @url_for
    lines << "END:VEVENT"
  end

  def utc(time)
    time.utc.strftime("%Y%m%dT%H%M%SZ")
  end

  def escape(text)
    text.to_s.gsub("\r\n", "\n").gsub(/[\\;,\n]/) { |char| ICS_ESCAPES[char] }
  end

  # Lines longer than 75 octets are folded with CRLF + space (RFC 5545 3.1)
  def fold(line)
    return line if line.bytesize <= 75

    chunks = []
    current = +""
    line.each_char do |char|
      if (current + char).bytesize > (chunks.empty? ? 75 : 74)
        chunks << current
        current = +""
      end
      current << char
    end
    chunks << current
    chunks.join("\r\n ")
  end
end
