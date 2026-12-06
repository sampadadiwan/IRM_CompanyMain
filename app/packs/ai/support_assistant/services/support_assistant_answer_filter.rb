# frozen_string_literal: true

# The last check on a Support Assistant answer before it is saved: the model has read code, the user
# must never see it. Rules, in order:
#
#   1. access explained  → the whole answer becomes the fixed reply (X35–X37; partial removal could
#                          still leak the rule)
#   2. secrets           → removed; super users alerted (X30, X31)
#   3. fenced code       → removed (X27)
#   4. file paths        → removed (X28)
#   5. code identifiers  → removed (X29)
#   6. mostly code       → if the removals took more than half the text, the whole answer becomes
#                          MOSTLY_CODE (X32)
#
# Links (E44, X54): a guide link (/user_guides/…#faq-12), an app path or a web address is kept whole — rules 4
# and 5 never cut its snake_case parts. A link into the code (a source file, an app/ or lib/ folder) is
# removed whole by rule 4.
#
# Layout-preserving (D14): it works inside lines and never touches the layout's own markup — section
# headings, key-figure bullets, table pipes, ✓/✗ checks, numbered steps, follow-ups. Amounts, dates,
# ids and job titles are never matched (E23).
#
# @see openspec/changes/add-support-assistant/design.md (card ⑦ Answer check)
class SupportAssistantAnswerFilter
  ACCESS_REPLY = "You don't have access to this, or it isn't available to you. Please contact support if you think you should."
  MOSTLY_CODE = "I couldn't explain this without showing internal details. Please contact support."
  REMOVED = "[removed]"

  # Rule 1 — a sentence that explains who may see or do what
  ACCESS_EXPLAINED = [
    # "can't see it because…", "doesn't have access", "lacks the permission", "isn't allowed to view"
    /\b(?:can(?:no|['’])t|cannot|unable to|not able to|isn['’]t able to|doesn['’]t have|does not have|don['’]t have|do not have|lacks?|isn['’]t allowed|is not allowed|not allowed to|isn['’]t authori[sz]ed|is not authori[sz]ed|not authori[sz]ed)\b[^.\n|]{0,80}\b(?:access|permissions?|roles?|rights?|authori[sz]ed|allowed|visible)\b/i,
    # "you need the Approver role", "requires the KYC permission"
    /\b(?:need|needs|require|requires|required)\b[^.\n|]{0,30}\b(?:role|permission|access right)s?\b/i,
    # "his investor access isn't approved", "the role was not granted"
    /\b(?:access|permission|role)s?\b[^.\n|]{0,40}\b(?:isn['’]t|is not|wasn['’]t|was not|not)\b[^.\n|]{0,20}\b(?:approved|granted|enabled|assigned|given)\b/i,
    # "only approved LP users can see", "only visible to"
    /\bonly (?:visible|available|shown) to\b/i
  ].freeze

  # Rule 4 — a path into the code base, with an optional line number
  PATH = %r{(?<![\w/])(?:app|lib|config|db|spec|features|docs|vendor|public)/[\w./-]+(?::\d+)?|\b[\w-]+\.(?:rb|erb|rake|yml|yaml|js)(?::\d+)?\b}

  # Rule 5 — code identifiers: Foo::Bar, Foo#bar, Foo.bar, snake_case_names and code in backticks
  IDENTIFIERS = [
    /`[^`\n]+`/,
    /\b[A-Z][A-Za-z0-9]*(?:::[A-Z][A-Za-z0-9]*)+(?:[#.][a-z_][a-z0-9_]*[?!]?)?/,
    /\b[A-Z][A-Za-z0-9]+[#.][a-z_][a-z0-9_]*[?!]?/,
    /\b[a-z][a-z0-9]*(?:_[a-z0-9]+)+[?!]?(?:\(\))?/
  ].freeze

  # A fenced block; one the model left open (or a cut-off answer) runs to the end of the text
  FENCE = /^[ \t]*(```|~~~)[^\n]*\n.*?(?:^[ \t]*\1[ \t]*$\n?|\z)/m
  # Private network addresses (servers, databases): never part of an answer to a GP
  PRIVATE_IP = /\b(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b/

  # Links the answer may keep (E44): a markdown link's target, a bare web address, or an app path such
  # as /user_guides/capital_calls_user_guide#faq-12. Rules 4 and 5 would otherwise strip the snake_case
  # parts and leave "(//#faq-12)".
  LINK = Regexp.union(
    /(?<=\]\()[^)\s]+(?=\))/,
    %r{https?://[^\s)<>\]]+},
    %r{(?<![\w/:.])/[a-z][\w-]*(?:/[\w%#?=&.~-]*)*}
  )
  # A link into the code base (a repository file, a folder of the app) is not kept: rules 4 and 5 apply
  CODE_LINK = %r{/(?:app|lib|config|db|spec|features|vendor)/}
  # Stands in for a kept link while rules 4 and 5 run: private-use characters and digits, which no rule matches
  LINK_MARK = /\u{E000}(\d+)\u{E001}/

  attr_reader :kinds

  # @param secrets [Array<String>] this firm's own key values (X31), compared exactly
  # @param on_secret [#call, nil] called once when a secret was removed (the alert)
  def initialize(secrets: [], on_secret: nil)
    @secrets = Array(secrets).compact_blank.select { |value| value.length >= 8 }
    @on_secret = on_secret
    @kinds = []
  end

  # @param text [String] the model's final answer
  # @return [String] the answer to save
  def call(text)
    @kinds = []
    original = text.to_s
    # Rule 1 — X35, X36, X37 (H16: the fixed reply itself is not an explanation)
    if access_explained?(original)
      @kinds << "access_explained"
      return ACCESS_REPLY
    end

    # Rules 2, 3 and the server-address rule run on the whole text, links included
    result = remove_secrets(original)
    result = remove(result, FENCE, "code")
    result = remove(result, PRIVATE_IP, "infrastructure")
    # E44 — links are set aside so rules 4 and 5 cannot cut them, then put back
    result, links = set_links_aside(result)
    result = remove(result, PATH, "path")
    IDENTIFIERS.each { |pattern| result = remove(result, pattern, "identifier") }
    result = restore_links(result, links)
    @kinds.uniq!

    # Rule 6 — X32: more than half the words were code
    if @kinds.any? && removed_share(original, result) > 0.5
      @kinds << "mostly_code"
      return MOSTLY_CODE
    end
    tidy(result)
  end

  private

  def access_explained?(text)
    prose = text.gsub(ACCESS_REPLY, "")
    ACCESS_EXPLAINED.any? { |pattern| prose.match?(pattern) }
  end

  # Rule 2 — provider key shapes and the firm's own keys; one alert per answer
  def remove_secrets(text)
    found = false
    result = SupportAssistantSecretScan::SHAPES.values.reduce(text) do |acc, shape|
      acc.gsub(shape) do
        found = true
        REMOVED
      end
    end
    @secrets.each do |secret|
      result = result.gsub(secret) do
        found = true
        REMOVED
      end
    end
    return result unless found

    @kinds << "secret"
    @on_secret&.call
    result
  end

  # E44, X54 — swaps each keepable link for a numbered mark.
  # @return [Array(String, Array<String>)] the text with marks, and the links in mark order
  def set_links_aside(text)
    links = []
    marked = text.gsub(LINK) do |link|
      # A link into the code, or naming a source file, is removed whole (rule 4): cutting only its file
      # name would leave the folder path in the link
      if link.match?(CODE_LINK) || link.match?(PATH)
        @kinds << "path"
        next ""
      end

      links << link
      "\u{E000}#{links.size - 1}\u{E001}"
    end
    [marked, links]
  end

  # @return [String] the text with every mark replaced by its link
  def restore_links(text, links)
    text.gsub(LINK_MARK) { links[Regexp.last_match(1).to_i] }
  end

  def remove(text, pattern, kind)
    changed = text.gsub(pattern) { "" }
    @kinds << kind if changed != text
    changed
  end

  # Closes the gaps removals leave inside a line ("because  in ." → "because in."); indentation and
  # line breaks — the layout — are kept.
  def tidy(text)
    text.gsub(/(?<=\S)[ \t]{2,}/, " ").gsub(/(?<=\S) +(?=[.,;:!?)])/, "")
  end

  # Share of the answer's letters and digits that the rules removed (markup is not counted)
  def removed_share(original, result)
    before = original.scan(/[[:alnum:]]/).size
    return 0.0 if before.zero?

    (before - result.scan(/[[:alnum:]]/).size).to_f / before
  end
end
