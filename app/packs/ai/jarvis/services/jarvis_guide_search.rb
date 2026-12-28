# frozen_string_literal: true

# "How do I..." on the fast path (add-jarvis-slow-brain D33, ③): the Support Assistant's own user-guide search (FAQ entries first, the
# synonyms and the ranking it already has) shaped for Jarvis. The model gets at most five passages of at most 1,500 characters; the screen
# gets the top one as numbered steps with an "Open the guide ›" link. Links are app paths only, never an outside host. Guide text is
# CapHive-written; it is still passed as data.
module JarvisGuideSearch
  MAX_PASSAGES = 5
  # However many FAQ entries match well, one place stays for the guides' own text
  MAX_STRONG_FAQS = 3
  # And with no strong FAQ entry, one place stays for the best of the others
  MAX_FIRST_PASSAGES = 3
  MAX_CHARS = 1_500
  NOT_FOUND_WORDS = "nothing found in the user guides"
  KEYWORDS_REQUIRED = "keywords are required"
  KEYWORDS_MAX = 200
  LINK = %r{\A/user_guides/[A-Za-z0-9_\-/]+(#[A-Za-z0-9_-]+)?\z}
  FAQ_HEADER = /^--- FAQ \d+: (?<title>.+?) \((?<url>\S+)\) ---$/
  PASSAGE_HEADER = /^--- Result \d+: (?<file>\S+) \(line (?<line>\d+)\) ---$/

  # The section search (GuideSectionSearch): whole sections, and the headings nearby for when the guide uses other words than the person.
  # JARVIS_GUIDE_SEARCH=lines goes back to the Support Assistant's passages of a few lines
  FAQS_WITH_SECTIONS = 2
  # Headings offered: the rest of the guide that matched best, then the next best of any guide
  MAX_HEADINGS = 40
  NEXT_BEST = 15
  MAX_OPENED = 3
  OPEN_UNKNOWN = "open takes keys from more_sections, as they are written there"

  Passage = Struct.new(:title, :url, :text, keyword_init: true)

  module_function

  # @param keywords [String]
  # @param open [Array<String>, nil] keys of sections to read, in place of a search
  # @return [String, nil] why the keywords are no good, nil when they are fine
  def check(keywords, open: nil)
    return (OPEN_UNKNOWN if opened(open).empty?) if Array(open).any?

    text = keywords.to_s.strip
    return KEYWORDS_REQUIRED if text.empty?

    "keywords are too long (at most #{KEYWORDS_MAX} characters)" if text.length > KEYWORDS_MAX
  end

  # @return [Hash] { "data" => what the model gets, "rows" => [], "words" => a sentence when nothing was found, "screen_html" =>, "slot" => }
  def call(keywords, open: nil)
    sections = opened(open)
    passages, more = if sections.any? then [sections.map { |section| section_passage(section) }, nil]
                     elsif by_line? then [passages_for(keywords).first(MAX_PASSAGES), nil]
                     else sections_for(keywords)
                     end
    return not_found if passages.empty?

    # on_screen tells the model what the card actually shows, so it never says "the steps are on screen" over a paragraph (review,
    # 2026-12-18: "How do I reissue a call notice?" drew the Call Notice Agent introduction, and Jarvis said "The first step is on screen")
    on_screen = numbered_steps(passages.first.text).size > 1 ? "numbered steps from the first passage" : "a paragraph from the first passage, no steps"
    data = { "on_screen" => on_screen,
             "passages" => passages.map { |passage| { "guide" => passage.title, "link" => passage.url, "text" => passage.text.truncate(MAX_CHARS) } }, "more_sections" => more.presence }.compact
    { "data" => data, "rows" => [], "screen_html" => card(passages.first), "slot" => "table" }
  end

  def not_found
    { "data" => {}, "rows" => [], "words" => NOT_FOUND_WORDS, "screen_html" => ApplicationController.render(partial: "jarvis/guide_card", locals: { passage: nil, steps: [] }), "slot" => "table" }
  end

  def by_line? = ENV["JARVIS_GUIDE_SEARCH"] == "lines"

  # The FAQ entries that match well, then the best whole sections; and the headings nearby, each with the key that opens it
  # @return [Array(Array<Passage>, Array<String>)]
  def sections_for(keywords)
    faqs = GuideSearch.new.call(keywords).hits.select(&:strong).first(FAQS_WITH_SECTIONS)
                      .map { |hit| Passage.new(title: hit.guide_title, url: safe_link(hit.url), text: "#{hit.question}\n#{hit.answer}") }
    found = GuideSectionSearch.new.call(keywords, limit: MAX_PASSAGES + NEXT_BEST, each_guide: 5)
    shown = found.first(MAX_PASSAGES - faqs.size)
    [faqs + shown.map { |section| section_passage(section) }, headings(found, shown)]
  end

  # "auditor's workings" is "Audit support as locked" in the guide: no search by words finds that, and a reader of the headings does
  def headings(found, shown)
    return [] if shown.empty?

    # The guide most of the best sections are from
    home = shown.group_by(&:file).values.max_by(&:size).first
    others = (found.drop(shown.size) + GuideSectionSearch.beside(home)).uniq { |section| GuideSectionSearch.key(section) }
    seen = shown.map { |section| GuideSectionSearch.key(section) }
    others.reject { |section| seen.include?(GuideSectionSearch.key(section)) || section.heading.blank? }.first(MAX_HEADINGS)
          .map { |section| "#{GuideSectionSearch.key(section)} #{section.heading.truncate(90)}" }
  end

  def opened(keys) = Array(keys).first(MAX_OPENED).filter_map { |key| GuideSectionSearch.at(key.to_s.split.first) }

  def section_passage(section)
    Passage.new(title: guide_title(section.file), url: safe_link(passage_link(section.file)), text: [section.heading, section.text].compact_blank.join("\n"))
  end

  # The search tool's text answer, taken apart, best first: the FAQ entries that match well, the guide passages, then the other FAQ entries.
  # Only the first few reach the model. With every FAQ entry first, loose matches from other guides pushed out the passage that had the answer.
  def passages_for(keywords)
    tool = SearchUserGuidesTool.new
    text = tool.execute(keywords: keywords.to_s.strip).to_s
    return [] if text.start_with?("No matching guides", "Please provide")

    blocks = text.split(/^(?=--- (?:FAQ|Result) )/).filter_map do |block|
      header, body = block.split("\n", 2)
      if (faq = FAQ_HEADER.match(header.to_s))
        Passage.new(title: faq[:title], url: safe_link(faq[:url]), text: faq_text(body.to_s))
      elsif (found = PASSAGE_HEADER.match(header.to_s))
        Passage.new(title: guide_title(found[:file]), url: safe_link(passage_link(found[:file])), text: body.to_s.strip)
      end
    end
    in_order(blocks, tool.last_strong_faqs).reject { |passage| passage.text.blank? }
  end

  # @param blocks [Array<Passage>] the FAQ entries, then the guide passages
  # @param strong [Array<Boolean>] for each FAQ entry, whether it is a strong match
  def in_order(blocks, strong)
    faqs = blocks.first(strong.size)
    first, rest = faqs.each_with_index.partition { |_, index| strong[index] }.map { |list| list.map(&:first) }
    passages = blocks.drop(strong.size)
    [*first.first(MAX_STRONG_FAQS), *passages.first(MAX_FIRST_PASSAGES), *first.drop(MAX_STRONG_FAQS), *rest, *passages.drop(MAX_FIRST_PASSAGES)]
  end

  # "Q: ...\nA: ..." -> the question and its answer
  def faq_text(body)
    body.delete_prefix('Q: ').sub("\nA: ", "\n").strip
  end

  def passage_link(file)
    "/user_guides/#{file.to_s.delete_prefix('docs/user_guides/').delete_suffix('.md')}"
  end

  def guide_title(file)
    File.basename(file.to_s, ".md").delete_suffix("_user_guide").tr("_", " ").titleize
  end

  # An app path or nothing: a host, a scheme or an odd character drops the link
  def safe_link(url)
    url.to_s.match?(LINK) ? url.to_s : nil
  end

  # The top passage as numbered steps and a link
  def card(passage)
    ApplicationController.render(partial: "jarvis/guide_card", locals: { passage: passage, steps: steps_of(passage.text) })
  end

  # Numbered lines of the passage become steps; with none, the first few sentences stand as one
  def steps_of(text)
    steps = numbered_steps(text).presence || [text.lines.drop_while { |line| line.start_with?("Q:") || line.strip.empty? }.join(" ").squish.truncate(400)]
    steps.map { |step| step.gsub(/[*_`#>]/, "").squish }.compact_blank.first(8)
  end

  def numbered_steps(text)
    text.lines.filter_map { |line| line.strip[/\A\d+[.)]\s+(.+)\z/, 1] }
  end
end
