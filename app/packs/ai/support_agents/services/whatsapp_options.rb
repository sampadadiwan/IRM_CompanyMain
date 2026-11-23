# frozen_string_literal: true

# An ordered set of choices offered in the WhatsApp chat — the assistant menu, the fund menu, or the
# options an assistant answer ends with — and the one place a reply is matched back to a choice,
# whether it was tapped (a WATI list or button reply carries the title), typed as a number or typed
# in full.
#
# WhatsApp shows 2–3 choices as reply buttons and 4–10 as a list; any other count goes out as
# numbered text. Display titles are fixed when the set is built and stored with it, so the title a
# tap echoes back is exactly the one held here.
#
# Stored in AgentChatSession#wa_metadata as an array of { "text", "title", "value" } hashes.
#
# @see openspec/changes/whatsapp-interactive-options/design.md (③ Choice set)
class WhatsappOptions
  BUTTON_TITLE_LIMIT = 20
  ROW_TITLE_LIMIT = 24
  DESCRIPTION_LIMIT = 72
  BUTTONS_SIZES = (2..3)
  LIST_SIZES = (4..10)

  # Appended to the assistant's prompt on WhatsApp only (GenericChatAgent). The web chat has its own
  # answer layout (AiChatAnswerLayout), whose Follow-ups section this mirrors.
  INSTRUCTIONS = <<~TEXT.squish
    This conversation is on WhatsApp. When you need the user to choose between a few alternatives
    (for example which fund, which period, or what to look at next), end your answer with a line
    "## Options" followed by 2 to 10 bullets, one choice each, written as the user would ask it
    (e.g. "- Show capital calls for Fund 1"). Keep each choice under 70 characters and put nothing
    after the bullets. The user sees them as buttons; do not also list them in the answer. Leave the
    section out when no choice is needed.
  TEXT

  # The heading that starts the Options section: "## Options", "**Options**" or "Options:"
  OPTIONS_HEADING = /\A\s*(?:\#{1,6}\s*|\*\*)?options(?:\*\*)?\s*:?\s*(?:\*\*)?\s*\z/i
  OPTION_BULLET = /\A\s*(?:[-*•]|\d{1,2}[.)])\s+(.+?)\s*\z/

  attr_reader :choices

  # Splits an assistant answer into its text and the choices of a trailing Options section (H3).
  # Only the last Options heading counts, and only when every non-blank line after it is a bullet;
  # with fewer than 2 or more than 10 bullets the answer is left whole, so its bullets reach the
  # investor as plain text (E6, X2).
  #
  # @param text [String] the assistant's answer
  # @return [Array(String, Array<String>)] the text without the section, and the choices
  def self.split_answer(text)
    lines = text.to_s.lines.map(&:chomp)
    heading = lines.rindex { |line| line.match?(OPTIONS_HEADING) }
    return [text.to_s, []] unless heading

    after = lines[(heading + 1)..].compact_blank
    bullets = after.map { |line| line[OPTION_BULLET, 1] }
    return [text.to_s, []] if bullets.any?(&:nil?)

    options = bullets.map { |bullet| bullet.gsub(/\*\*|`/, "").strip }.compact_blank
    return [text.to_s, []] unless options.size.between?(BUTTONS_SIZES.min, LIST_SIZES.max)

    [lines[0...heading].join("\n").rstrip, options]
  end

  # Rebuilds a set saved in wa_metadata. Also reads the numbered-hash shape menus were saved in
  # before this change ({"1" => {"fund_name" => …, "fund_id" => …}}), so a menu that is open while
  # the release goes out still matches.
  #
  # @param data [Array<Hash>, Hash, nil]
  # @return [WhatsappOptions, nil]
  def self.from_metadata(data)
    case data
    when Array
      new(data) if data.any?
    when Hash
      return if data.empty?

      new(data.sort_by { |number, _| number.to_i }.map do |_, entry|
        { "text" => entry["label"] || entry["fund_name"], "value" => entry.except("label", "fund_name") }
      end)
    end
  end

  # @param choices [Array<Hash>] each { text:, value: } (string or symbol keys); a "title" is kept
  #   when given (a rebuilt set), otherwise worked out
  def initialize(choices)
    entries = choices.map { |choice| choice.to_h.transform_keys(&:to_s) }
    titles = unique_titles(entries.map { |entry| entry["text"].to_s.strip })
    @choices = entries.each_with_index.map do |entry, i|
      { "text" => entry["text"].to_s.strip, "title" => entry["title"].presence || titles[i], "value" => entry["value"] }
    end
  end

  delegate :size, to: :choices

  # @return [Symbol] :buttons, :list or :text
  def form
    return :buttons if BUTTONS_SIZES.cover?(size)
    return :list if LIST_SIZES.cover?(size)

    :text
  end

  # List rows for WATI. A shortened title carries the full text as its description (E4).
  # @return [Array<Hash>] { title:, description: }
  def rows
    choices.map do |choice|
      row = { title: choice["title"] }
      row[:description] = shorten(choice["text"], DESCRIPTION_LIMIT) if choice["title"] != choice["text"]
      row
    end
  end

  # @return [Array<Hash>] { text: } reply buttons for WATI
  def buttons
    choices.map { |choice| { text: choice["title"] } }
  end

  # @return [String] "1 - Fund 1 (INR)\n2 - One (INR)…" — the order a list or buttons show
  def numbered_text
    choices.each_with_index.map { |choice, i| "#{i + 1} - #{choice['text']}" }.join("\n")
  end

  # The choice a reply means: a tapped title, a typed number, or the typed full text, each ignoring
  # case (H1, H4, E1, E2, E7, E9). Anything else is not a match.
  #
  # @param reply [String]
  # @return [Hash, nil] the choice ({ "text", "title", "value" })
  def match(reply)
    reply = reply.to_s.strip
    return if reply.empty?

    by_title = choices.find { |choice| choice["title"].casecmp?(reply) }
    return by_title if by_title
    return choices[reply.to_i - 1] if reply.match?(/\A\d{1,2}\z/) && reply.to_i.between?(1, size)

    choices.find { |choice| choice["text"].casecmp?(reply) }
  end

  # @return [Array<Hash>] the set as stored in wa_metadata
  def to_metadata
    choices
  end

  private

  # "Domestic Opportunities Fund (INR)" → "Domestic Opportunities…" (24): cut, drop trailing spaces, add "…"
  def shorten(text, limit)
    text.length <= limit ? text : "#{text[0, limit - 1].rstrip}…"
  end

  # Titles fit WhatsApp's limit for the form the set is sent in (20 for buttons, 24 for list rows)
  # and are unique within the set, because a tap is matched by its title alone (E5).
  def unique_titles(texts)
    limit = texts.size <= BUTTONS_SIZES.max ? BUTTON_TITLE_LIMIT : ROW_TITLE_LIMIT
    used = Set.new
    texts.map do |text|
      base = shorten(text, limit)
      title = base
      number = 1
      while used.include?(title.downcase)
        number += 1
        suffix = " #{number}"
        title = "#{base[0, limit - suffix.length].rstrip}#{suffix}"
      end
      used << title.downcase
      title
    end
  end
end
