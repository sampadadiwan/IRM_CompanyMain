# `/caphive …` (slack-capture card ⑦): help, `note|task|event <investor>: <rest>`. Kind-specific parsing
# of the rest — task: "due Nov 28", "@Raj" or a Slack mention; event: "Nov 25 15:00-15:30" or a date
# alone for all day. Worked examples H8, H9, E15–E18, H11, H12, E19–E22.
module SlackCommandParser
  KINDS = %w[note task event].freeze
  DATE = /(?<date>\d{4}-\d{2}-\d{2}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* \d{1,2}|\d{1,2} (?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*)/i
  TIMES = /(?<start>\d{1,2}:\d{2})\s*(?:-|–|to)\s*(?<end>\d{1,2}:\d{2})/
  Parsed = Data.define(:action, :kind, :owner_name, :attrs)

  module_function

  def call(text, today: Time.zone.today)
    words = text.to_s.strip
    return Parsed.new(action: :help, kind: nil, owner_name: nil, attrs: {}) if words.empty? || words.casecmp?("help")

    kind, rest = words.split(/\s+/, 2)
    kind = kind.to_s.downcase
    owner, body = rest.to_s.split(":", 2)
    return Parsed.new(action: :usage, kind:, owner_name: nil, attrs: {}) unless KINDS.include?(kind) && body # E17

    Parsed.new(action: :save, kind:, owner_name: owner.strip, attrs: send(:"#{kind}_attrs", body.strip, today))
  end

  def note_attrs(body, today) = { text: body, on: today }

  def task_attrs(body, today)
    attrs = { text: body.dup }
    if (m = body.match(/\bdue\s+#{DATE}/io))
      attrs[:due] = date(m[:date], today)
      attrs[:text] = attrs[:text].sub(m[0], "")
    end
    if (m = attrs[:text].match(/<@([UW][A-Z0-9]+)(?:\|[^>]*)?>/))
      attrs[:assignee_external_id] = m[1]
      attrs[:text] = attrs[:text].sub(m[0], "")
    elsif (m = attrs[:text].match(/(?:^|\s)@([A-Za-z][\w.'-]*)/))
      attrs[:assignee_name] = m[1]
      attrs[:text] = attrs[:text].sub(m[0], " ")
    end
    attrs.merge(text: attrs[:text].squish)
  end

  # "AGM follow-up call Nov 25 15:00-15:30" in the firm's time zone; a date alone is all day
  def event_attrs(body, today)
    attrs = { text: body.dup }
    if (m = body.match(DATE)) && (day = date(m[:date], today))
      attrs[:on] = day
      attrs[:text] = attrs[:text].sub(m[0], "")
      if (t = attrs[:text].match(TIMES))
        attrs[:start_time] = Time.zone.parse("#{day.iso8601} #{t[:start]}")
        attrs[:end_time] = Time.zone.parse("#{day.iso8601} #{t[:end]}")
        attrs[:text] = attrs[:text].sub(t[0], "")
      end
    end
    attrs.merge(text: attrs[:text].squish)
  end

  # "Nov 28" means the next Nov 28 (this year or next)
  def date(token, today)
    parsed = Date.parse(token)
    return parsed if token.match?(/\d{4}/)

    parsed < today ? parsed.next_year : parsed
  rescue Date::Error
    nil
  end
end
