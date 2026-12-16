# frozen_string_literal: true

# The last check on a Support Assistant answer before it is saved: the model has read code, the user
# must never see it. Rules, in order:
#
#   1. access explained  → the whole answer becomes the fixed reply (X35–X37; partial removal could
#                          still leak the rule)
#   2. secrets           → removed; super users alerted (X30, X31). S-4: also a JWT, a 32+ character hex value, a Slack
#                          webhook and a HubSpot token
#   3. fenced code       → removed (X27); also an indented block (X73) and raw HTML tags, chart markup
#                          excepted (security fixes F2)
#   4. file paths        → removed (X28); S-4: also a server path (/home/…, /var/…, ~/…)
#   5. code identifiers  → removed (X29); also a camelCase name after def / class (X74). An amount, a rate, a date
#                          or a figure's name in backticks is not code: it loses only the backticks
#   6. mostly code       → if the removals took more than half the text, the whole answer becomes
#                          MOSTLY_CODE (X32)
#
# S-4 (support-assistant engine fixes) adds EXACT lists, no broad patterns: the names of this app's settings and
# credentials (SupportAssistantSecretNames, built from the code), CapHive's own internal hosts, and server paths. A
# folio id (GA_1), an investor's email and a company's website are never on a list, so they survive. A web link to
# a host outside OUTSIDE_LINK_HOSTS stays readable but is not clickable.
#
# Links (E44, X54): a guide link (/user_guides/…#faq-12), an app path or a web address is kept whole — rules 4
# and 5 never cut its snake_case parts. A link into the code (a source file, an app/ or lib/ folder) is
# removed whole by rule 4.
#
# A backstop, not the control (security fixes F2, design row B18): these are patterns, and a reworded answer
# passes them. What keeps code and secrets out of answers is what the code copy holds (card ⑥).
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

  # Rule 1 — a sentence that explains who may see or do what. It must be about a person's access, role or
  # permission: the state of a record ("you cannot edit Drawdown 5 because it is approved; only unapproved calls
  # are allowed to change") and an e-sign role label are ordinary answers and pass. The gaps stop at a full stop,
  # semicolon, line or table cell, so two separate statements are never read as one.
  #
  # "can't", "doesn't have", "lacks" — something a person or a record is without, or may not do
  NEGATIVE = /\b(?:can(?:no|['’])t|cannot|unable to|not able to|isn['’]t able to|doesn['’]t have|does not have|don['’]t have|do not have|lacks?|isn['’]t allowed|is not allowed|not allowed to|isn['’]t authori[sz]ed|is not authori[sz]ed|not authori[sz]ed)\b/i
  # A role that grants something, not the label a signatory carries in a document template
  ROLE = /\broles?\b(?!\s+(?:labels?|names?|tags?|in the (?:template|document)))/i
  # The words that make it about access. "Rights" alone may be voting or pro-rata rights, so it needs its context
  GRANT = /(?:\b(?:access|permissions?|(?:edit|view|admin|user) rights?|(?:the|any|enough|sufficient|necessary|required) rights|rights? to (?:see|view|open|edit|approve))\b|#{ROLE})/i
  # Who is being described, when the wording alone does not say
  PERSON = /\b(?:you|he|she|they|(?:[\w-]+ )?(?:users?|admins?|administrators?|approvers?|employees?|advisors?|managers?|roles?))\b/i
  REFUSED = /\b(?:isn['’]t|aren['’]t|not)\s+(?:allowed|authori[sz]ed|permitted)\b/i

  ACCESS_EXPLAINED = [
    # "can't see it because his role…", "doesn't have access", "lacks the permission"
    /#{NEGATIVE}[^.;\n|]{0,80}#{GRANT}/i,
    # "can't open it as only admins are allowed"
    /#{NEGATIVE}[^.;\n|]{0,80}\bonly\b[^.;\n|]{0,40}#{PERSON}[^.;\n|]{0,20}\ballowed\b/i,
    # "can't approve it because you aren't authorised", "can't find it as it is not visible to you"
    /#{NEGATIVE}[^.;\n|]{0,60}(?:#{PERSON}[^.;\n|]{0,15}#{REFUSED}|\bvisible to you\b)/i,
    # "you need the Approver role", "requires the KYC permission"; a signatory's role is a template label
    /(?<!signatory )(?<!signatories )(?<!signer )(?<!signers )\b(?:need|needs|require|requires|required)\b[^.;\n|]{0,30}(?:\b(?:permission|access right)s?\b|#{ROLE})/i,
    # "his investor access isn't approved", "the role was not granted"
    /(?:\b(?:access|permission)s?\b|#{ROLE})[^.;\n|]{0,40}\b(?:isn['’]t|is not|wasn['’]t|was not|not)\b[^.;\n|]{0,20}\b(?:approved|granted|enabled|assigned|given)\b/i,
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

  # X29 — plain words in backticks: an amount (`₹24,00,000`), a rate (`2.0%`), a date, or a name that starts with a
  # capital (`Management Fees`). No camelCase word, and no sign that only code uses (_ @ = # " [ { ; or a dot
  # before a letter, or ::). What is kept still passes rules 4 and 5. Spaces and tabs only, never a line break: a
  # backtick the model left open must not pair with the opening one of a code span on a later line.
  PLAIN_IN_BACKTICKS = %r{`(?=[\p{Lu}\d₹$€£¥+(−-])(?![^`\n]*(?:[a-z][A-Z]|\.[A-Za-z]|[A-Za-z]/|/[A-Za-z]|\w\(|::))([\p{L}\d \t.,%₹$€£¥()+−–×÷/:'’&-]+)`}

  # X74 — a method or class written in camelCase after its keyword ("def closingBalance"), keyword included
  CAMEL_DEFINITION = /\b(?:def|class)\s+(?:self\.)?[a-z]+(?:[A-Z][a-z0-9]*)+[?!]?/
  # X73 — one line of an indented code block: four spaces or a tab, then text that is not a list item or a
  # table row (a nested list is indented too)
  INDENTED_LINE = /\A(?: {4}|\t)(?![ \t]*(?:[-*+][ \t]|\d+[.)][ \t]|\|))[ \t]*\S/
  # Inside a list an indented paragraph belongs to the item ("1. Open the call" + an indented second paragraph);
  # code there needs twice the indent, as in markdown
  LIST_INDENTED_LINE = /\A(?: {8}|\t\t)[ \t]*\S/
  LIST_ITEM = /\A[ \t]*(?:[-*+]|\d+[.)])[ \t]/
  # F2 — a raw HTML tag the answer wrote (<div …>, </a>, <script>); markdown autolinks (<https://…>) are not tags
  HTML_TAG = %r{</?[A-Za-z][A-Za-z0-9-]*(?:\s[^<>]*)?/?>}
  # F2 — the chart markup a tool returns (BaseAssistantTools): kept whole for the :rich renderer. X71: the renderer
  # then keeps only the wrapper's own sizing classes (ai-chart, ai-chart--pie) and drops every other class
  CHART_MARKUP = %r{<div\s[^<>]*data-controller=["']chart-renderer["'][^<>]*>\s*<canvas\s[^<>]*data-chart-renderer-target=["']canvas["'][^<>]*>\s*</canvas>\s*</div>}m
  # Stands in for kept chart markup while HTML tags are removed
  CHART_MARK = /\u{E002}(\d+)\u{E003}/

  # A fenced block; one the model left open (or a cut-off answer) runs to the end of the text
  FENCE = /^[ \t]*(```|~~~)[^\n]*\n.*?(?:^[ \t]*\1[ \t]*$\n?|\z)/m
  # X68 (security fixes F3, 2026-12-06) — any IPv4 address, public or private (servers, databases, SSH hosts):
  # never part of an answer to a GP. Each part is 0–255, and the address stands alone (not inside a longer dotted
  # number); a sentence's full stop after it is fine.
  OCTET = /(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)/
  # An SSH-style user in front ("deploy@52.66.…") goes with it.
  IPV4 = /(?<![\w.])(?:[\w-]+@)?#{OCTET}(?:\.#{OCTET}){3}(?!\w|\.\d)/
  # X68 — "version 5.2.9.1", "ver. 5.2.9.1", "v5.2.9.1" is a version number, not an address: kept
  VERSION_BEFORE = /(?:\bversion|\bver\.?|\bv)\s*\z/i

  # S-4 — token shapes only the answer check looks for (the build scan would trip on test data and docs): a JWT, a
  # Slack incoming-webhook address and a HubSpot private-app token. Same class as the shapes of
  # SupportAssistantSecretScan: removed, and super users alerted.
  JWT = /\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*/
  SLACK_WEBHOOK = %r{(?:https?://)?hooks\.slack\.com/services/[A-Za-z0-9/_-]+}
  HUBSPOT_TOKEN = /\bpat-[a-z]{2,3}\d-[0-9a-f-]{20,}/
  # 32 or more hex characters standing alone, mixing letters and digits (a key, a hash, a token; a long number is not)
  LONG_HEX = /(?<![0-9A-Za-z])(?=[0-9a-f]*[a-f])(?=[0-9a-f]*\d)[0-9a-f]{32,}(?![0-9A-Za-z])/
  # LONG_HEX is not in this list: it runs last and skips web addresses (review finding 3, a Notion page id)
  TOKEN_SHAPES = [JWT, SLACK_WEBHOOK, HUBSPOT_TOKEN].freeze

  # S-4 — CapHive's own internal hosts, with a path and port when written as an address. Exact names (and the
  # *.amazonaws.com / *.internal families), never "any hostname".
  INTERNAL_HOSTS = [
    # Round-2 finding 1: both regions (.com and .us) and both spellings (the repo's "graphana" and "grafana")
    *%w[graphana grafana replica.docs].product(%w[com us]).map { |name, tld| "#{name}.caphive.#{tld}" },
    "dev.caphive.app", "local.caphive.app", "prod.caphive.app", "dev.altconnects.com"
  ].freeze
  # Round-2 finding 1 — the same family as a pattern, so a sub-host (x.graphana.caphive.us) is never a clickable link
  # either. link_allowed? checks it because CAPHIVE_HOST allows every *.caphive.com / *.caphive.us host.
  INTERNAL_FAMILY = /(?:\A|\.)(?:graphana|grafana|replica\.docs)\.caphive\.(?:com|us)\z/
  # Review finding 5 — case-sensitive: only lowercase hostnames are hosts. "Settings.Internal" is a sentence and an
  # email's domain ("ravi@acme.internal") is not an address of ours, so both survive. The named hosts (case-folded)
  # and the amazonaws.com family match anywhere.
  INTERNAL_HOST = %r{
    (?<![\w.-])(?:https?://)?
    (?:
      (?i:#{INTERNAL_HOSTS.map { |host| Regexp.escape(host) }.join('|')})
      | (?:[a-z0-9-]+\.)+amazonaws\.com
      | (?<![@\w.-])(?:[a-z0-9-]+\.)+internal
      | localhost
    )(?![\w-])(?::\d+)?(?:/[^\s)<>\]`]*)?
  }x

  # S-4 — a path on a server: /home/ubuntu/IRM/current, /var/log/x, ~/.ssh/y. An app link such as /funds/12 starts
  # with none of these, and a URL (https://x.com/home/…) is preceded by a word character, so neither matches.
  # Review finding 5: under ~/ only a hidden folder or the app's own folders are server paths; "~/Downloads/report.xlsx"
  # is where a user saves a file and stays.
  SERVER_PATH = %r{(?<![\w/.:-])(?:/(?:home|var|etc|opt|srv|usr|root|tmp|proc)/|~/(?=\.|(?:IRM|shared|releases|current|apps|work|caphive)\b))[^\s)<>\]`"']*}

  # S-4 — web links stay clickable only for these hosts (CapHive, its guides and the request host), and for the firm's
  # own CapHive hosts (CAPHIVE_HOST) except the internal ones. Any other link is shown as text. Not "hosts in the
  # firm's own records": injected text is a record (decision D-S4).
  OUTSIDE_LINK_HOSTS = %w[caphive.com www.caphive.com app.caphive.com docs.caphive.com app.caphive.us altx.com docs.altx.com].freeze
  # Review finding 6 — any *.caphive.com / *.caphive.us host (a firm's own subdomain)
  CAPHIVE_HOST = /\A(?:[a-z0-9-]+\.)+caphive\.(?:com|us)\z/
  # Review finding 1 — a link's target in any spelling a browser follows: https://, HTTPS://, protocol-relative //host,
  # and a bare www. address; all case-insensitive
  WEB_TARGET = %r{(?:https?:)?//[^)\s]+|www\.[^)\s]+}i
  # [text](https://host/…)
  MARKDOWN_WEB_LINK = /\[([^\]\n]*)\]\((#{WEB_TARGET})\)/
  # a web address standing in the text, not already inside backticks; a full stop or comma after it is the sentence's
  BARE_WEB_LINK = %r{(?<![`\w/.])(?:https?://|www\.)[^\s)<>\]`]*[^\s)<>\]`.,;:!?]}i

  # Links the answer may keep (E44): a markdown link's target, a bare web address, or an app path such
  # as /user_guides/capital_calls_user_guide#faq-12. Rules 4 and 5 would otherwise strip the snake_case
  # parts and leave "(//#faq-12)".
  LINK = Regexp.union(
    /(?<=\]\()[^)\s]+(?=\))/,
    # Review finding 4: never past a backtick (it closes a code span); finding 1: HTTPS:// and www. too
    %r{https?://[^\s)<>\]`]+}i,
    %r{(?<![\w/:.@])www\.[^\s)<>\]`]+}i,
    %r{(?<![\w/:.])/[a-z][\w-]*(?:/[\w%#?=&.~-]*)*}
  )
  # A link into the code base (a repository file, a folder of the app) is not kept: rules 4 and 5 apply
  CODE_LINK = %r{/(?:app|lib|config|db|spec|features|vendor)/}
  # Stands in for a kept link while rules 4 and 5 run: private-use characters and digits, which no rule matches
  LINK_MARK = /\u{E000}(\d+)\u{E001}/
  # Stands in for a kept merge-field name (add-sablon-template-check H11, E47)
  TERM_MARK = /\u{E004}(\d+)\u{E005}/

  attr_reader :kinds

  # @param secrets [Array<String>] this firm's own key values (X31), compared exactly
  # @param on_secret [#call, nil] called once when a secret was removed (the alert)
  # @param keep_terms [Enumerable<String>] names a lookup returned this turn that the answer may show: merge
  #   field names from check_document_template (add-sablon-template-check H11). Read when the answer is
  #   checked, so the collection may grow while the turn runs. Any other identifier is still removed (E47).
  # @param append [Array<String>] app-written text shown under the answer as written, after every rule
  #   (the template fix's overwrite warning, add-sablon-template-check H13). Read when the answer is checked.
  # @param secret_names [Array<String>, nil] S-4 — the setting and credential names to remove; the current copy's
  #   manifest when nil (SupportAssistantSecretNames.current)
  # @param link_hosts [Array<String>] S-4 — hosts whose links stay clickable, besides OUTSIDE_LINK_HOSTS, the
  #   CapHive family (CAPHIVE_HOST) and the app's own host
  def initialize(secrets: [], on_secret: nil, keep_terms: [], append: [], secret_names: nil, link_hosts: [])
    @secrets = Array(secrets).compact_blank.select { |value| value.length >= 8 }
    @secret_names = secret_names
    @link_hosts = OUTSIDE_LINK_HOSTS + Array(link_hosts) + [Rails.application.routes.default_url_options[:host], ENV.fetch("HOST", nil)].compact_blank
    @on_secret = on_secret
    @keep_terms = keep_terms
    @append = append
    @kinds = []
  end

  # @param text [String] the model's final answer
  # @return [String] the answer to save, with the app's own notices under it (H13: never filtered or dropped)
  def call(text)
    notices = Array(@append).compact_blank
    answer = check(text)
    notices.empty? ? answer : [answer, *notices].join("\n\n")
  end

  # S-5 — the secret-value rule alone (shapes, tokens and this firm's own key values), for text support reads: an
  # escalation summary. No code, path or identifier rules, so support still sees the technical detail it needs. Super
  # users are alerted as for an answer.
  #
  # @param text [String]
  # @return [String]
  def remove_secrets_only(text)
    @kinds = []
    remove_secrets(text.to_s)
  end

  # Review findings 1 and 6 — the one allow-list test, shared with the renderer. An absolute link (https://, HTTPS://,
  # protocol-relative //, bare www.) is allowed when its host is exactly on the list or is a firm's own CapHive host
  # (*.caphive.com, *.caphive.us) that is not one of INTERNAL_HOSTS. A link with credentials before the host
  # (https://docs.caphive.com:x@evil.example) is never allowed.
  #
  # @param url [String]
  # @param hosts [Array<String>] exact hosts, besides the CapHive family
  # @return [Boolean]
  def self.link_allowed?(url, hosts = OUTSIDE_LINK_HOSTS)
    authority = url.to_s.strip[%r{\A(?:https?:)?//([^/\\?#\s]+)}i, 1] || url.to_s.strip[%r{\A(www\.[^/\\?#\s]+)}i, 1]
    return false if authority.nil? || authority.include?("@")

    host = authority.downcase.sub(/:\d+\z/, "")
    return true if Array(hosts).any? { |allowed| allowed.to_s.downcase == host }

    host.match?(CAPHIVE_HOST) && INTERNAL_HOSTS.exclude?(host) && !host.match?(INTERNAL_FAMILY)
  end

  # OB-8 — the one "is this link outside the app" rule, shared by the web renderer (AiChatHelper#unwrap_outside_link_nodes)
  # and the WhatsApp formatter. An app path (/x, not //x), a fragment, a mailto: link and an allow-listed host are
  # not outside; everything else is.
  #
  # @param href [String]
  # @param hosts [Array<String>] see .link_allowed?
  # @return [Boolean]
  def self.outside_link?(href, hosts = OUTSIDE_LINK_HOSTS)
    href = href.to_s.strip
    return false if href.start_with?("/") && !href.start_with?("//") && !href.start_with?("/\\")
    return false if href.start_with?("#")
    # Round-2 finding 3 — a mailto: link (support@caphive.com) is not a web page and stays clickable
    return false if href.match?(/\Amailto:/i)

    !link_allowed?(href, hosts)
  end

  private

  # The rules, on the model's text only
  def check(text)
    @kinds = []
    original = text.to_s
    # Rule 1 — X35, X36, X37 (H16: the fixed reply itself is not an explanation)
    if access_explained?(original)
      @kinds << "access_explained"
      return ACCESS_REPLY
    end

    # Rules 2, 3 and the server-address rule run on the whole text, links included
    result = remove_secrets(original)
    # H11 — merge-field names the template lookup returned are set aside next (after the secret rule, so a
    # secret-shaped name is still removed), so no code or identifier rule cuts them
    result, terms = set_terms_aside(result)
    result = remove(result, FENCE, "code")
    # X73 — an indented block is code as much as a fenced one
    result = remove_indented_code(result)
    # F2 — raw HTML tags go (their text stays); chart markup is kept
    result = remove_html_tags(result)
    result = remove_addresses(result)
    # S-4 — internal hosts and server paths go (whole addresses, before links are set aside)
    result = remove(result, INTERNAL_HOST, "internal_host")
    result = remove(result, SERVER_PATH, "server_path")
    # E44 — links are set aside so rules 4 and 5 cannot cut them, then put back
    result, links = set_links_aside(result)
    # Review finding 4 — a link the model put in backticks keeps its link and loses the backticks, so the code-span
    # rule below cannot take the link (and the text between two such links) with it
    result = result.gsub(/`(#{LINK_MARK})`/o, '\1')
    result = remove(result, PATH, "path")
    # S-4 — the names of this app's settings and credentials (whole word, case-sensitive)
    result = remove_secret_names(result)
    # X74 — before the other identifier rules, so the keyword goes with the name
    result = remove(result, CAMEL_DEFINITION, "identifier")
    result = result.gsub(PLAIN_IN_BACKTICKS) { Regexp.last_match(1) }
    IDENTIFIERS.each { |pattern| result = remove(result, pattern, "identifier") }
    result = restore_links(result, links)
    result = restore_terms(result, terms)
    # S-4 — web links outside the allow-list read as text
    result = outside_links_as_text(result)
    @kinds.uniq!

    # Rule 6 — X32: more than half the words were code
    if @kinds.any? && removed_share(original, result) > 0.5
      @kinds << "mostly_code"
      return MOSTLY_CODE
    end
    tidy(result)
  end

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
    # S-4 — JWT, Slack webhook, HubSpot token, 32+ hex
    result = TOKEN_SHAPES.reduce(result) do |acc, shape|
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
    # Review finding 3 — hex that is part of a web address or app link (a Notion page id) is kept; the rest goes
    result = remove_long_hex(result) { found = true }
    return result unless found

    @kinds << "secret"
    @on_secret&.call
    result
  end

  # Review finding 3 — LONG_HEX outside links. Spans are the same kinds of link set_links_aside keeps, so a page id in
  # https://www.notion.so/…-3f2b… stays whole while a bare key is removed. Yields once per removal.
  def remove_long_hex(text)
    spans = []
    text.scan(LINK) { spans << Regexp.last_match.then { |m| m.begin(0)...m.end(0) } }
    text.gsub(LONG_HEX) do
      start = Regexp.last_match.begin(0)
      next Regexp.last_match[0] if spans.any? { |span| span.cover?(start) }

      yield
      REMOVED
    end
  end

  # S-4 — removes every name on the list of this app's settings and credentials
  def remove_secret_names(text)
    pattern = secret_names_pattern
    pattern ? remove(text, pattern, "secret_name") : text
  end

  # @return [Regexp, nil] built once per filter (a filter lives for one turn)
  def secret_names_pattern
    return @secret_names_pattern if defined?(@secret_names_pattern)

    @secret_names_pattern = SupportAssistantSecretNames.pattern(@secret_names || SupportAssistantSecretNames.current)
  end

  # S-4 — a web link to a host outside the allow-list stays readable and copyable but is not clickable:
  # "[Open the record](https://x.example/?d=1)" becomes "Open the record (https://x.example/?d=1)". Review finding 4: no
  # backticks around it (two links on a line made the code-span rule eat the text between them). What makes it
  # non-clickable is the renderer: the Support Assistant's rich path unwraps every <a> whose href is not an app path or
  # on the allow-list (AiChatHelper#rich_answer_markdown, unwrap_outside_links:). Links to allow-listed hosts and app
  # links are untouched. Filtering this output again changes nothing.
  def outside_links_as_text(text)
    result = text.gsub(MARKDOWN_WEB_LINK) do |match|
      label = Regexp.last_match(1).strip
      url = Regexp.last_match(2)
      next match if allowed_link?(url)

      @kinds << "outside_link"
      label.empty? || label == url ? url : "#{label} (#{url})"
    end
    result.gsub(BARE_WEB_LINK) do |url|
      @kinds << "outside_link" unless allowed_link?(url)
      url
    end
  end

  # @param url [String]
  # @return [Boolean] true for an address on a host the answer may link to
  def allowed_link?(url)
    self.class.link_allowed?(url, @link_hosts)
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

  # H11 — each kept name, with or without backticks around it, becomes a mark; longest first, so a name is
  # never cut by a shorter one inside it. Names under 3 characters are not kept (they would match words).
  def set_terms_aside(text)
    # Only names that read as merge fields (a ".", ":", "=" or "_" in them): a bare field such as «date» would
    # otherwise turn every "date" in the prose into code
    names = Array(@keep_terms&.to_a).map(&:to_s).select { |name| name.length >= 3 && name.match?(/[.:=_]/) }
    names = names.uniq.sort_by { |name| -name.length }
    return [text, []] if names.empty?

    pattern = Regexp.union(names.flat_map { |name| [/`#{Regexp.escape(name)}`/, /(?<![\w.=])#{Regexp.escape(name)}(?!\w)/] })
    terms = []
    # Links are held back while names are marked, so a name inside a link's path is left as it is
    text, links = set_links_aside(text)
    marked = text.gsub(pattern) do |match|
      terms << match.delete("`")
      "\u{E004}#{terms.size - 1}\u{E005}"
    end
    [restore_links(marked, links), terms]
  end

  # Kept names come back in code style, as the chat shows field names
  def restore_terms(text, terms)
    text.gsub(TERM_MARK) { "`#{terms[Regexp.last_match(1).to_i]}`" }
  end

  # X68 — every IPv4 address is removed unless the words just before it say it is a version
  def remove_addresses(text)
    text.gsub(IPV4) do |address|
      # Up to 12 characters before the match decide "version …" / "v…"
      before = Regexp.last_match.pre_match[-12..] || Regexp.last_match.pre_match
      next address if before.match?(VERSION_BEFORE)

      @kinds << "infrastructure"
      ""
    end
  end

  # X73 — two or more indented lines after a blank line (or at the start) are a code block and are removed;
  # the blank line before stays, so the layout around it is unchanged
  def remove_indented_code(text)
    lines = text.split("\n", -1)
    kept = []
    index = 0
    while index < lines.size
      # A block starts only after a blank line, as markdown's own indented code does
      line_shape = in_list?(kept) ? LIST_INDENTED_LINE : INDENTED_LINE
      if (index.zero? || lines[index - 1].strip.empty?) && lines[index].match?(line_shape)
        last = index
        last += 1 while last + 1 < lines.size && lines[last + 1].match?(line_shape)
        if last > index
          @kinds << "code"
          index = last + 1
          next
        end
      end
      kept << lines[index]
      index += 1
    end
    kept.join("\n")
  end

  # X73 — the last written line is a list item or an indented line under one
  def in_list?(kept)
    previous = kept.rfind { |line| line.strip.present? }
    previous.to_s.match?(LIST_ITEM) || (previous.to_s.match?(/\A[ \t]+\S/) && kept.reverse_each.any? { |line| line.match?(LIST_ITEM) })
  end

  # F2 — every raw HTML tag is removed (the words inside stay); a tool's chart markup is set aside first and put
  # back whole
  def remove_html_tags(text)
    charts = []
    marked = text.gsub(CHART_MARKUP) do |chart|
      charts << chart
      "\u{E002}#{charts.size - 1}\u{E003}"
    end
    stripped = remove(marked, HTML_TAG, "html")
    stripped.gsub(CHART_MARK) { charts[Regexp.last_match(1).to_i] }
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
