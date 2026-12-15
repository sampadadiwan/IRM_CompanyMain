# frozen_string_literal: true

# View helpers for the AI chat kit (app/packs/ai/ai_chat/views/ai_chat): answer rendering, follow-ups,
# sidebar titles and status badges. Moved out of the Support Console so every chat screen draws
# answers the same way.
#
# @see openspec/changes/ai-chat-kit/design.md (card ④ Answer renderer)
module AiChatHelper
  # Matches the closing section SupportConsoleClientBrief asks every answer to end with.
  SOURCES_HEADING = /\A\s*where this comes from\s*:?\s*\z/i

  # X24 — :strict mode (the Support Console). Its answers quote client data, which a planted prompt
  # can steer. So, unlike :rich (MarkdownHelper's cleaner, which keeps charts), nothing here loads by
  # itself or reaches into the page: no img/canvas (a remote image would send data out on render), no
  # id/class (could clobber Turbo targets), no data-* (could attach a Stimulus controller). Links
  # stay, but only http(s) and opened on a click.
  ANSWER_TAGS = %w[h1 h2 h3 h4 h5 h6 p a strong em del br hr ul ol li table thead tbody tr th td pre code blockquote].freeze
  ANSWER_ATTRIBUTES = %w[href title].freeze

  # The answer layout SupportConsoleClientBrief asks for. A section is recognised by its heading's
  # text alone, so an answer written before the layout existed simply has no such sections.
  SUMMARY_HEADING = /\A\s*(summary|final analysis|conclusion|answer|in short)\s*:?\s*\z/i
  FIGURES_HEADING = /\A\s*(key figures|key numbers|figures|stats|statistics)\s*:?\s*\z/i
  # Kept for answers saved before Follow-ups replaced it: they still show their Questions card.
  QUESTIONS_HEADING = /\A\s*(questions|open questions|questions for you)\s*:?\s*\z/i
  FOLLOW_UPS_HEADING = /\A\s*(follow-?ups?|follow-?up questions|suggested questions|next questions)\s*:?\s*\z/i
  # The most suggested next questions shown above the composer (E44).
  MAX_FOLLOW_UPS = 3
  # Optional widgets (AiChatAnswerLayout::WIDGETS) — drawn only when the answer has the section.
  VERDICT_HEADING = /\A\s*verdict\s*:?\s*\z/i
  CHECKS_HEADING = /\A\s*checks?\s*:?\s*\z/i
  WHAT_TO_DO_HEADING = /\A\s*(what to do|how to fix( it)?|next steps)\s*:?\s*\z/i
  # A Verdict's opening word → [theme colour, icon]; anything else leaves the section as plain text.
  VERDICTS = {
    /\Amatch(es|ed)?\b/i => %w[success ti-circle-check],
    /\Amismatch\b/i => %w[danger ti-alert-triangle],
    /\A(can'?t|cannot) tell\b/i => %w[secondary ti-help-circle]
  }.freeze
  # A Checks bullet's mark: ✓ holds, ✗ does not.
  CHECK_PASS = /\A\s*[✓✔✅]\s*/
  CHECK_FAIL = /\A\s*[✗✘❌]\s*/
  # Failed checks first; each state's icon.
  CHECK_ORDER = { fail: 0, pass: 1 }.freeze
  CHECK_ICONS = { fail: "ti-circle-x text-danger", pass: "ti-circle-check text-success" }.freeze
  # Status words in a table's Status column → badge colour (danger first, so "Overpaid" is not "Paid").
  STATUS_BADGE_COLOURS = [
    [/\A(overdue|failed|rejected|cancell?ed|expired|mismatch|overpaid|underpaid|blocked|error)\b/i, "danger"],
    [/\A(paid|completed?|approved|verified|done|active|matched|reconciled|closed|settled)\b/i, "success"],
    [/\A(pending|partially|partly|due|in progress|draft|open|awaiting|scheduled|unverified)\b/i, "warning"]
  ].freeze

  # "Label: value" — the shape of one Key figures bullet (the label is usually bold).
  FIGURE_ITEM = /\A\s*([^:]{1,60}?)\s*:\s*(.+)\z/m

  # Key figures are drawn as cards only when they are headline numbers: at most this many, each value
  # short. More, or a sentence for a value (a finding per record), stays a plain list (E41).
  FIGURE_CARDS_MAX = 4
  FIGURE_VALUE_MAX = 32

  # The data-* a chart in a :rich answer needs (MarkdownHelper's chart renderer); nothing else may
  # attach behaviour.
  RICH_DATA_ATTRIBUTES = %w[data-controller data-chart-renderer-spec-value data-chart-renderer-target].freeze
  # X71 — the only classes a :rich answer may carry itself: the chart wrapper's sizing (MarkdownHelper's
  # "ai-chart ai-chart--pie"). Every other class an answer wrote is dropped, so text planted in data cannot
  # draw a page-covering overlay ("position-fixed top-0 w-100 h-100 …"); decorate_answer_elements adds the
  # Bootstrap classes afterwards from fixed lists.
  RICH_CLASS_TOKEN = /\Aai-chart(?:--[A-Za-z-]+)?\z/
  # X71 — an absolute link opens in a new tab and carries no opener, referrer or ranking
  OUTSIDE_LINK_REL = "noopener noreferrer nofollow"

  # Record pages an answer may link to in :strict mode (X45): a record's show page on this site, by
  # numeric id. Anything else relative stays text — an answer steered by client data must not be able to
  # point at a page that acts on a click (X46). SupportConsoleClientBrief lists the same paths.
  RECORD_LINK_RESOURCES = %w[funds capital_commitments capital_calls capital_remittances capital_distributions
                             capital_distribution_payments investors investor_kycs account_entries
                             portfolio_investments valuations kpi_reports documents deals].freeze
  RECORD_LINK_PATH = %r{\A/(?:#{RECORD_LINK_RESOURCES.join('|')})/\d+\z}

  # A hidden personal value as the AI writes it: ‹PAN·a91c0b7e-44d1›, ‹EMAIL› or ‹HIDDEN›.
  HIDDEN_VALUE = /‹([A-Z_]+)[^‹›]*›/
  HIDDEN_ABBREVIATIONS = %w[PAN IFSC DOB SSN EIN].freeze

  # The renderer's two modes (design card ④): :strict keeps X24 for the Support Console; :rich is
  # MarkdownHelper#markdown_to_html's allow-list (charts kept) for the other chat screens.
  ANSWER_MODES = %i[strict rich].freeze

  # A turn's or conversation's status as a badge: [theme colour, icon, label]. Shared by the answer
  # (ai_chat/_answer) and the sidebar row (ai_chat/_conversation), so a status reads the same in both.
  # A completed answer has none; "escalated" is a conversation handed to a human (Customer Support).
  AI_CHAT_STATUS_BADGES = {
    "queued" => %w[primary ti-loader Running],
    "running" => %w[primary ti-loader Running],
    "stopped" => %w[secondary ti-player-stop Stopped],
    "failed" => ["danger", "ti-alert-circle", "Not answered"],
    "refused" => ["danger", "ti-lock", "Access ended"],
    "escalated" => %w[warning ti-headset Escalated]
  }.freeze

  # E46 — a sidebar title: the first question without the quote marks it was often pasted with.
  #
  # @param question [String, nil]
  # @return [String]
  def ai_chat_title(question)
    question.to_s.squish.sub(/\A["'“‘]+/, "").sub(/["'”’]+\z/, "").presence || "New conversation"
  end

  # H15 — when a sidebar conversation last changed: the time today, the locale's date before that.
  #
  # @param time [ActiveSupport::TimeWithZone]
  # @return [String]
  def ai_chat_when(time)
    time.to_date == Time.zone.today ? l(time, format: :time_only) : l(time.to_date)
  end

  # E21 — the sidebar group a conversation falls in, ChatGPT-style, by when it last changed.
  #
  # @param time [ActiveSupport::TimeWithZone]
  # @return [String] "Today", "Yesterday", "Previous 7 days" or "Older"
  def ai_chat_group(time)
    today = Time.zone.today
    day = time.to_date
    if day == today then "Today"
    elsif day == today - 1 then "Yesterday"
    elsif day > today - 7 then "Previous 7 days"
    else "Older"
    end
  end

  # Renders an answer's markdown with Bootstrap structure (H13): Summary as a card, Key figures as
  # stat cards, Questions as a list group, tables/quotes/code with Bootstrap classes, and the
  # "Where this comes from" section folded into a collapsed <details>. Follow-ups are left out;
  # the composer shows them (ai_follow_ups). An answer without those
  # headings (E40), or still streaming before them, keeps the element-level classes only.
  #
  # X36 — the classes are added here, after the sanitizer has stripped every class the answer
  # itself carried (:strict), and are chosen only from fixed lists by element name or heading text.
  #
  # @param text [String] the answer's markdown
  # @param mode [Symbol] :strict (Support Console, X24) or :rich (charts allowed, E8)
  # @param ask_buttons [Boolean] give each Questions-card item an Ask button (H16) — every kit thread
  #   handles them (ai_chat_thread#askNow)
  # @param record_names [Hash{String => String}] record path → name to show beside its links
  # @param unwrap_outside_links [Boolean] Support Assistant only (review finding 1, design S-4): in :rich mode, a link
  #   that is not an app path and not on SupportAssistantAnswerFilter's allow-list is shown as its text. The in-app
  #   assistants leave it off and render links as before.
  # @return [ActiveSupport::SafeBuffer]
  # @raise [ArgumentError] for an unknown mode
  def ai_answer_html(text, mode:, ask_buttons: true, record_names: {}, unwrap_outside_links: false)
    fragment = Nokogiri::HTML5.fragment(ai_chat_markdown(text, mode, unwrap_outside_links:).to_s)

    # Element-level classes first, so the sections built below carry them along.
    decorate_answer_elements(fragment)

    # Then turn each recognised section into its Bootstrap block.
    answer_sections(fragment).each do |heading, body|
      next if heading.nil?

      # H14 — follow-ups are shown once, as buttons above the composer, not in the answer.
      if follow_ups_heading?(heading)
        ([heading] + body).each(&:remove)
        next
      end
      next if body.none? { |n| n.element? || n.text.strip.present? }

      block = answer_section_block(fragment.document, heading, body, ask_buttons:)
      next unless block

      # The block takes the heading's place; the body nodes have moved into it.
      heading.replace(block)
    end

    if mode == :strict
      hidden_value_badges(fragment)
      name_record_links(fragment, record_names)
    end

    # The input was already sanitized by answer_markdown_html; only our own fixed markup was added.
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end

  # One step of how an answer was worked out, with hidden personal values named as in the answer.
  #
  # @param step [String]
  # @return [String]
  def ai_chat_step(step)
    step.to_s.gsub(HIDDEN_VALUE) { "[#{hidden_value_label(Regexp.last_match(1))}]" }
  end

  # H14 — the suggested next questions at the end of an answer, for the composer's buttons.
  # Plain text only (X37): whatever markup a bullet carried is dropped.
  #
  # @param text [String] the answer's markdown
  # @return [Array<String>] at most MAX_FOLLOW_UPS questions, in the answer's order
  def ai_follow_ups(text)
    # A cheap text check first: the composer looks back through every completed answer, and ones
    # written before Follow-ups existed should not each be rendered and parsed on every turn.
    return [] unless text.to_s.match?(/follow-?up|suggested questions|next questions/i)

    fragment = Nokogiri::HTML5.fragment(ai_chat_markdown(text, :strict).to_s)
    _heading, body = answer_sections(fragment).find { |h, _| h && follow_ups_heading?(h) }
    return [] unless body

    # Bullets as the brief asks; paragraphs when the answer wrote them that way.
    items = answer_list_items(body)
    items = body.select { |n| n.element? && n.name == "p" } if items.empty?
    items.map { |item| item.text.squish }.compact_blank.first(MAX_FOLLOW_UPS)
  end

  # H14 / H18 — the follow-ups to offer above the question box: those of the most recent answered answer
  # that has any (so a running or failed turn, or a newer answer without follow-ups, does not hide them),
  # and which of them were asked since (marked Asked).
  #
  # @param items [Array<AiChatItem>] the thread, oldest first
  # @return [Array(Array<String>, Set<String>)] the questions, and those already asked
  def ai_chat_follow_ups(items)
    items.each_with_index.reverse_each do |item, index|
      next if item.question? || item.status != :answered

      questions = ai_follow_ups(item.content)
      next if questions.empty?

      asked = items[(index + 1)..].select(&:question?).to_set { |question| question.content.to_s.squish }
      return [questions, asked]
    end
    [[], Set.new]
  end

  private

  # @param heading [Nokogiri::XML::Element]
  # @return [Boolean]
  def follow_ups_heading?(heading)
    heading.text.strip.match?(FOLLOW_UPS_HEADING)
  end

  # no-pii H20 — hidden personal values as badges: their codes mean nothing to a person.
  #
  # @param fragment [Nokogiri::HTML5::DocumentFragment]
  def hidden_value_badges(fragment)
    fragment.xpath(".//text()[contains(., '‹')]").each do |node|
      parts = node.text.split(/(‹[A-Z_]+[^‹›]*›)/)
      next if parts.one?

      node.replace(Nokogiri::XML::NodeSet.new(fragment.document, parts.map { |part| hidden_value_node(fragment.document, part) }))
    end
  end

  def hidden_value_node(document, part)
    kind = part[HIDDEN_VALUE, 1]
    return Nokogiri::XML::Text.new(part, document) unless kind

    badge = Nokogiri::XML::Node.new("span", document)
    badge["class"] = "badge bg-secondary-subtle text-secondary"
    badge["title"] = "Personal data is hidden from the AI"
    badge.content = hidden_value_label(kind)
    badge
  end

  # Abbreviations keep their capitals: "hidden PAN", "hidden name".
  def hidden_value_label(kind)
    return "hidden" if kind == "HIDDEN"

    "hidden #{HIDDEN_ABBREVIATIONS.include?(kind) ? kind : kind.downcase.tr('_', ' ')}"
  end

  # no-pii H24 — the person's name after each link to their record. The AI never had it.
  #
  # @param fragment [Nokogiri::HTML5::DocumentFragment]
  # @param record_names [Hash{String => String}]
  def name_record_links(fragment, record_names)
    return if record_names.empty?

    fragment.css("a[href]").each do |link|
      name = record_names[link["href"]]
      next unless name

      label = Nokogiri::XML::Node.new("span", fragment.document)
      label["class"] = "text-muted"
      label.content = " (#{name})"
      link.add_next_sibling(label)
    end
  end

  # Bootstrap classes on the plain markdown elements, wherever they sit in the answer.
  #
  # @param fragment [Nokogiri::HTML5::DocumentFragment]
  def decorate_answer_elements(fragment)
    # One heading size for the whole answer, whatever level the markdown used.
    fragment.css("h1, h2, h3, h4, h5, h6").each { |h| h["class"] = "h6 mt-4 mb-2" }

    # Tables: the app's .table look, inside a bordered card that scrolls sideways when wide.
    fragment.css("table").each do |table|
      # A Status column's known status words as coloured badges (no choice for the assistant).
      badge_status_column(table)
      table["class"] = "table table-sm table-hover align-middle mb-0"
      wrap = Nokogiri::XML::Node.new("div", fragment.document)
      wrap["class"] = "card border shadow-none overflow-hidden mb-3"
      scroll = Nokogiri::XML::Node.new("div", fragment.document)
      scroll["class"] = "table-responsive"
      table.replace(wrap)
      wrap.add_child(scroll)
      scroll.add_child(table)
    end

    # Quotes read as a callout; code blocks as a shaded panel.
    fragment.css("blockquote").each { |q| q["class"] = "alert alert-info py-2 px-3 mb-3" }
    fragment.css("pre").each { |pre| pre["class"] = "bg-body-tertiary rounded-3 p-3 small mb-3" }
  end

  # Splits the answer's top-level nodes at its headings. A heading is a markdown heading, or a
  # paragraph that is only a known section title (often bold).
  # E42 — "Where this comes from" is last (the brief puts it there), so everything after it is its
  # body, its own sub-headings ("### Code", "### Lookups") included.
  #
  # @param fragment [Nokogiri::HTML5::DocumentFragment]
  # @return [Array<Array(Nokogiri::XML::Element, Array<Nokogiri::XML::Node>)>] [heading, body] pairs;
  #   the nodes before the first heading come first, with a nil heading
  def answer_sections(fragment)
    sections = [[nil, []]]
    fragment.children.each do |node|
      in_sources = sections.last[0]&.text&.match?(SOURCES_HEADING)
      if !in_sources && answer_heading?(node)
        sections << [node, []]
      else
        sections.last[1] << node
      end
    end
    sections
  end

  # @param node [Nokogiri::XML::Node]
  # @return [Boolean]
  def answer_heading?(node)
    return false unless node.element?
    return true if node.name.match?(/\Ah[1-6]\z/)

    # A paragraph counts only when it is exactly one of the layout's titles.
    node.name == "p" &&
      [SOURCES_HEADING, SUMMARY_HEADING, FIGURES_HEADING, QUESTIONS_HEADING, FOLLOW_UPS_HEADING,
       VERDICT_HEADING, CHECKS_HEADING, WHAT_TO_DO_HEADING].any? { |re| node.text.match?(re) }
  end

  # The Bootstrap block for one recognised section, or nil to leave the section as plain text.
  #
  # @param doc [Nokogiri::XML::Document]
  # @param heading [Nokogiri::XML::Element]
  # @param body [Array<Nokogiri::XML::Node>]
  # @param ask_buttons [Boolean] passed through to the Questions card
  # @return [Nokogiri::XML::Element, nil]
  def answer_section_block(doc, heading, body, ask_buttons:)
    title = heading.text.strip.delete_suffix(":").strip
    case title
    when SOURCES_HEADING then answer_sources_block(doc, body)
    when SUMMARY_HEADING then answer_summary_block(doc, title, body)
    when FIGURES_HEADING then answer_figures_block(doc, heading, body)
    when QUESTIONS_HEADING then answer_questions_block(doc, title, body, ask_buttons:)
    when VERDICT_HEADING then answer_verdict_block(doc, body)
    when CHECKS_HEADING then answer_checks_block(doc, title, body)
    when WHAT_TO_DO_HEADING then answer_steps_block(doc, title, body)
    end
  end

  # "Where this comes from": collapsed, so the explanation reads first.
  def answer_sources_block(doc, body)
    details = ai_chat_node(doc, "details", "aic-sources mt-3")
    summary = ai_chat_node(doc, "summary")
    summary.inner_html = '<i class="ti ti-file-code me-1"></i>Where this comes from'
    details.add_child(summary)
    wrap = ai_chat_node(doc, "div", "aic-sources-body")
    body.each { |n| wrap.add_child(n) }
    details.add_child(wrap)
    details
  end

  # Summary / final analysis: a card with the section's own title in its header.
  def answer_summary_block(doc, title, body)
    card = ai_chat_node(doc, "div", "card shadow-sm mb-3")
    card.add_child(answer_card_header(doc, "ti-bulb", "text-primary", title))
    card_body = ai_chat_node(doc, "div", "card-body")
    body.each { |n| card_body.add_child(n) }
    card.add_child(card_body)
    card
  end

  # Key figures: one stat card per "Label: value" bullet, in NumberStatsComponent's markup.
  # E41 — bullets of another shape stay as a list under the cards; with none of that shape the
  # section stays plain text (nil).
  def answer_figures_block(doc, heading, body)
    items = answer_list_items(body)
    figures = items.filter_map do |li|
      label, value = li.text.strip.match(FIGURE_ITEM)&.captures
      [li, label, value] if label && value.present?
    end
    return nil if figures.empty?
    # Not headline numbers (too many, or a sentence as a value): the section stays a plain list
    return nil if figures.size > FIGURE_CARDS_MAX || figures.any? { |_li, _label, value| value.strip.length > FIGURE_VALUE_MAX }

    section = ai_chat_node(doc, "div")
    # The heading stays, so the cards are introduced like every other section — rebuilt as a
    # heading at the answer's one size, since it may have been a bold paragraph.
    title = ai_chat_node(doc, "h6", "h6 mt-4 mb-2")
    title.content = heading.text.strip
    section.add_child(title)
    row = ai_chat_node(doc, "div", "row g-0 mb-3")
    figures.each do |li, label, value|
      li.remove
      row.add_child(answer_stat_card(doc, label, value))
    end
    section.add_child(row)
    # Whatever was not a figure (an intro line, odd bullets) follows the cards; emptied lists go.
    body.each { |n| answer_list?(n) && n.element_children.none? ? n.remove : section.add_child(n) }
    section
  end

  # One Key figures tile: a light, compact box — the value at the answer's own size, the label small and
  # muted underneath (no shadow, no coloured accent: figures support the answer, they do not shout).
  def answer_stat_card(doc, label, value)
    col = ai_chat_node(doc, "div", "col-sm-6 col-lg-3 d-flex")
    card = ai_chat_node(doc, "div", "card m-1 border bg-body-tertiary shadow-none flex-fill aic-figure")
    card_body = ai_chat_node(doc, "div", "card-body px-3 py-2")
    # aic-figure-value / aic-figure-label: what the PPT export reads (ppt_export_controller.js)
    figure = ai_chat_node(doc, "div", "fw-semibold mb-0 aic-figure-value")
    figure.content = value.strip
    caption = ai_chat_node(doc, "div", "small text-body-secondary aic-figure-label")
    caption.content = label.strip
    card_body.add_child(figure)
    card_body.add_child(caption)
    card.add_child(card_body)
    col.add_child(card)
    col
  end

  # Questions: a card holding a list group, one item per question, each with an Ask button.
  def answer_questions_block(doc, title, body, ask_buttons:)
    items = answer_list_items(body)
    # Questions written as paragraphs instead of bullets count too.
    items = body.select { |n| n.element? && n.name == "p" } if items.empty?
    return nil if items.empty?

    card = ai_chat_node(doc, "div", "card shadow-sm mb-3")
    card.add_child(answer_card_header(doc, "ti-help-circle", "text-info", title))
    group = ai_chat_node(doc, "ul", "list-group list-group-flush")
    items.each do |item|
      # Read before the children move: the question as plain text, for its Ask button (X38).
      question = item.text.squish
      li = ai_chat_node(doc, "li", "list-group-item d-flex gap-2")
      li.inner_html = '<i class="ti ti-help-circle text-info mt-1"></i>'
      text = ai_chat_node(doc, "div", "flex-grow-1")
      item.children.each { |c| text.add_child(c) }
      li.add_child(text)
      li.add_child(answer_ask_button(doc, question)) if ask_buttons && question.present?
      group.add_child(li)
    end
    card.add_child(group)
    # Anything else in the section (an intro line) sits above the list.
    rest = body.reject { |n| items.include?(n) || answer_list?(n) }
    unless rest.none? { |n| n.element? || n.text.strip.present? }
      intro = ai_chat_node(doc, "div", "card-body pb-0")
      rest.each { |n| intro.add_child(n) }
      group.add_previous_sibling(intro)
    end
    # The questions' text has moved into the list group; drop the emptied lists and paragraphs.
    body.each { |n| n.remove if answer_list?(n) || items.include?(n) }
    card
  end

  # Verdict: a coloured banner for Matches / Mismatch / Can't tell, then the one-sentence reason.
  # An opening word that is none of these leaves the section as plain text (nil).
  def answer_verdict_block(doc, body)
    text = body.map(&:text).join(" ").squish
    colour, icon = VERDICTS.find { |pattern, _| text.match?(pattern) }&.last
    return nil unless colour

    label = text[VERDICTS.keys.find { |pattern| text.match?(pattern) }]
    reason = text.sub(/\A#{Regexp.escape(label)}\s*[—–\-:.]?\s*/, "")
    banner = ai_chat_node(doc, "div", "alert alert-#{colour} d-flex align-items-start gap-2 py-2 px-3 mb-3")
    banner["data-ai-chat-verdict"] = label.downcase.tr("'", "").tr(" ", "_")
    banner.inner_html = %(<i class="ti #{icon} mt-1"></i>)
    content = ai_chat_node(doc, "div")
    strong = ai_chat_node(doc, "strong")
    strong.content = label.capitalize
    content.add_child(strong)
    content.add_child(Nokogiri::XML::Text.new(" #{reason}", doc)) if reason.present?
    banner.add_child(content)
    body.each(&:remove)
    banner
  end

  # Checks: ✓ / ✗ bullets as a list group, failed checks first. Without any marked bullet the section stays
  # plain text (nil).
  def answer_checks_block(doc, title, body)
    items = answer_list_items(body)
    marked = items.map { |li| [li, check_state(li.text)] }
    return nil if marked.none? { |_, state| state }

    card = ai_chat_node(doc, "div", "card shadow-sm mb-3")
    card.add_child(answer_card_header(doc, "ti-list-check", "text-primary", title))
    group = ai_chat_node(doc, "ul", "list-group list-group-flush")
    marked.sort_by { |_, state| CHECK_ORDER.fetch(state, 2) }.each do |li, state|
      icon = CHECK_ICONS.fetch(state, "ti-point text-muted")
      row = ai_chat_node(doc, "li", "list-group-item d-flex gap-2")
      row["data-ai-chat-check"] = state.to_s
      row.inner_html = %(<i class="ti #{icon} mt-1"></i>)
      text = ai_chat_node(doc, "div", "flex-grow-1")
      li.children.each { |child| text.add_child(child) }
      strip_check_mark(text)
      row.add_child(text)
      group.add_child(row)
    end
    card.add_child(group)
    body.each(&:remove)
    card
  end

  # @param text [String] a check bullet's text
  # @return [Symbol, nil] :fail (✗), :pass (✓) or nil (no mark)
  def check_state(text)
    if text.match?(CHECK_FAIL) then :fail
    elsif text.match?(CHECK_PASS) then :pass
    end
  end

  # The ✓ / ✗ at the start of a check's first text, which the icon now shows.
  def strip_check_mark(node)
    first_text = node.xpath(".//text()").find { |t| t.text.strip.present? }
    first_text&.content = first_text.text.sub(CHECK_FAIL, "").sub(CHECK_PASS, "")
  end

  # What to do: the numbered steps in a card. Without a list the section stays plain text (nil).
  def answer_steps_block(doc, title, body)
    items = answer_list_items(body)
    return nil if items.empty?

    card = ai_chat_node(doc, "div", "card shadow-sm mb-3")
    card.add_child(answer_card_header(doc, "ti-tool", "text-primary", title))
    steps = ai_chat_node(doc, "ol", "list-group list-group-flush list-group-numbered")
    items.each do |li|
      step = ai_chat_node(doc, "li", "list-group-item")
      li.children.each { |child| step.add_child(child) }
      steps.add_child(step)
    end
    card.add_child(steps)
    # Anything else in the section (an intro line) sits above the steps.
    rest = body.reject { |n| answer_list?(n) }
    unless rest.none? { |n| n.element? || n.text.strip.present? }
      intro = ai_chat_node(doc, "div", "card-body pb-0")
      rest.each { |n| intro.add_child(n) }
      steps.add_previous_sibling(intro)
    end
    body.each { |n| n.remove if answer_list?(n) }
    card
  end

  # Known status words in a table's "Status" column become coloured badges; other cells are untouched.
  #
  # @param table [Nokogiri::XML::Element]
  def badge_status_column(table)
    headers = table.css("thead th").map { |th| th.text.strip }
    index = headers.index { |h| h.match?(/\Astatus\z/i) }
    return unless index

    table.css("tbody tr").each do |row|
      cell = row.css("td")[index]
      text = cell&.text.to_s.strip
      colour = STATUS_BADGE_COLOURS.find { |pattern, _| text.match?(pattern) }&.last
      next unless colour

      badge = ai_chat_node(table.document, "span", "badge fw-normal bg-#{colour}-subtle text-#{colour}")
      badge.content = text
      cell.children.each(&:remove)
      cell.add_child(badge)
    end
  end

  # H16 — sends the question straight away (ai_chat_thread_controller#askNow). Only this
  # fixed button carries a data-action; the question is a plain-text attribute value, never markup.
  def answer_ask_button(doc, question)
    button = ai_chat_node(doc, "button", "btn btn-sm btn-outline-primary flex-shrink-0 align-self-start")
    button["type"] = "button"
    button["title"] = "Ask this now"
    # Its own accessible name, so it is not one more button called just "Ask".
    button["aria-label"] = "Ask: #{question}"
    button["data-action"] = "ai-chat-thread#askNow"
    button["data-prompt"] = question
    button.inner_html = '<i class="ti ti-arrow-up"></i>Ask'
    button
  end

  # A card header: icon + the section's title, as text (never markup from the answer). The icon
  # sits inside the h6, as in the app's other card headers, so the two line up on one centre.
  def answer_card_header(doc, icon, colour, title)
    header = ai_chat_node(doc, "div", "card-header bg-transparent")
    label = ai_chat_node(doc, "h6", "mb-0 d-flex align-items-center")
    label.inner_html = %(<i class="ti #{icon} #{colour} me-2"></i>)
    label.add_child(Nokogiri::XML::Text.new(title, doc))
    header.add_child(label)
    header
  end

  # @param body [Array<Nokogiri::XML::Node>]
  # @return [Array<Nokogiri::XML::Element>] the top-level bullets of the section's lists
  def answer_list_items(body)
    body.select { |n| answer_list?(n) }.flat_map { |list| list.element_children.select { |c| c.name == "li" } }
  end

  def answer_list?(node)
    node.element? && %w[ul ol].include?(node.name)
  end

  # @return [Nokogiri::XML::Element] a new element with an optional fixed class list
  def ai_chat_node(doc, name, css_class = nil)
    node = Nokogiri::XML::Node.new(name, doc)
    node["class"] = css_class if css_class
    node
  end

  # The answer's markdown as sanitised HTML, by mode.
  #
  # @param text [String] the answer's markdown
  # @param mode [Symbol] :strict or :rich
  # @return [ActiveSupport::SafeBuffer]
  # @raise [ArgumentError] for an unknown mode
  def ai_chat_markdown(text, mode, unwrap_outside_links: false)
    raise ArgumentError, "unknown answer mode #{mode.inspect}" unless ANSWER_MODES.include?(mode)
    return ActiveSupport::SafeBuffer.new if text.blank?
    # E8 — :rich is MarkdownHelper's allow-list (charts kept); X6 — it drops scripts and on*=.
    return rich_answer_markdown(text, unwrap_outside_links:) if mode == :rich

    strict_answer_markdown(text)
  end

  # @param text [String] the answer's markdown
  # @return [ActiveSupport::SafeBuffer] MarkdownHelper's HTML without the answer's own ids, and with
  #   data-* only for the chart renderer (X40) — an answer must not take the place of the page's
  #   own elements (e.g. id="assistant-composer") or attach other Stimulus controllers — and without
  #   the answer's own classes (X71).
  # @param unwrap_outside_links [Boolean] Support Assistant only: see ai_answer_html
  def rich_answer_markdown(text, unwrap_outside_links: false)
    fragment = Nokogiri::HTML5.fragment(markdown_to_html(text).to_s)
    # Review finding 1 — before the pass below, so an unwrapped link's text is not decorated as a link
    unwrap_outside_link_nodes(fragment) if unwrap_outside_links
    fragment.traverse do |node|
      next unless node.element?

      # X40 — no ids of the answer's own
      node.remove_attribute("id")
      node.attribute_nodes.each do |attr|
        next unless attr.name.start_with?("data-")

        keep = RICH_DATA_ATTRIBUTES.include?(attr.name) && (attr.name != "data-controller" || attr.value == "chart-renderer")
        node.remove_attribute(attr.name) unless keep
      end
      # X71 — classes: only the chart wrapper's (a planted chart-renderer element gets no other class either)
      rich_answer_classes(node)
      # X71 — outside links: new tab, no opener or referrer
      outside_link_attributes(node) if node.name == "a"
    end
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end

  # Review finding 1 (design S-4) — an <a> whose href is neither an app path (/x, not //x), nor a fragment, nor on the
  # allow-list is replaced by its text (as a text node, never parsed as markup). Whatever the filter let through in
  # another spelling (HTTPS://, //host, www., a reference-style link) therefore never renders as a link.
  def unwrap_outside_link_nodes(fragment)
    fragment.css("a").each do |link|
      href = link["href"].to_s.strip
      next if href.start_with?("/") && !href.start_with?("//") && !href.start_with?("/\\")
      next if href.start_with?("#")
      # Round-2 finding 3 — a mailto: link (support@caphive.com) is not a web page and stays clickable
      next if href.match?(/\Amailto:/i)
      next if SupportAssistantAnswerFilter.link_allowed?(href, support_assistant_link_hosts)

      link.replace(Nokogiri::XML::Text.new(link.text, link.document))
    end
  end

  # @return [Array<String>] the hosts a Support Assistant answer may link to besides the CapHive family: the list, the
  #   app's own host and the request's
  def support_assistant_link_hosts
    SupportAssistantAnswerFilter::OUTSIDE_LINK_HOSTS +
      [Rails.application.routes.default_url_options[:host], ENV.fetch("HOST", nil), (request.host if respond_to?(:request) && request)].compact_blank
  end

  # X71 — keeps only RICH_CLASS_TOKEN classes on a node; drops the attribute when none is left.
  def rich_answer_classes(node)
    return unless node["class"]

    kept = node["class"].split.grep(RICH_CLASS_TOKEN)
    kept.any? ? node["class"] = kept.join(" ") : node.remove_attribute("class")
  end

  # X71 — an absolute http(s) link opens in a new tab with OUTSIDE_LINK_REL.
  # H40 — an app link (a record's view_link such as /tasks/12) keeps its href and opens as a whole-page
  # visit: the chat window is a <turbo-frame>, so without data-turbo-frame="_top" Turbo would load the
  # record page into the frame, find no matching frame in it and show the frame-error card instead.
  def outside_link_attributes(node)
    href = node["href"].to_s.strip

    # Outside the app: a new tab that cannot reach back to this page
    # Round-2 finding 3 — a protocol-relative allow-listed link (//docs.caphive.com/x) is outside the app too
    if href.match?(%r{\A(?:https?:)?//}i)
      node["target"] = "_blank"
      node["rel"] = OUTSIDE_LINK_REL
    # Inside the app (a path from the site root, not a protocol-relative //host link): leave the frame
    elsif href.start_with?("/") && !href.start_with?("//")
      node["data-turbo-frame"] = "_top"
    end
  end

  # @param text [String] the answer's markdown
  # @return [ActiveSupport::SafeBuffer] HTML with only ANSWER_TAGS / ANSWER_ATTRIBUTES (X24)
  def strict_answer_markdown(text)
    scrubber = Rails::Html::PermitScrubber.new
    scrubber.tags = ANSWER_TAGS
    scrubber.attributes = ANSWER_ATTRIBUTES
    # E47 — markdown_to_html renders with no_intra_emphasis, so snake_case names are not italicised.
    fragment = Nokogiri::HTML5.fragment(sanitize(markdown_to_html(text).to_s, scrubber: scrubber))
    fragment.css("a").each do |link|
      href = link["href"].to_s
      # Anything but an absolute http(s) link or a record page (X45) becomes its text — as a text node:
      # replace(String) would parse the decoded text as markup, turning "[&lt;img onerror…&gt;](/x)" into
      # a live tag (X39).
      next link.replace(Nokogiri::XML::Text.new(link.text, link.document)) unless href.match?(%r{\Ahttps?://}i) || href.match?(RECORD_LINK_PATH)

      link["target"] = "_blank"
      link["rel"] = "noopener noreferrer nofollow"
    end
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end
end
