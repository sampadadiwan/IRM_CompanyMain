# frozen_string_literal: true

# "How do I..." on the fast path (add-jarvis-slow-brain D33, ③): the Support Assistant's own user-guide search (FAQ entries first, the
# synonyms and the ranking it already has) shaped for Jarvis. The model gets at most three passages of at most 1,500 characters; the screen
# gets the top one as numbered steps with an "Open the guide ›" link. Links are app paths only, never an outside host. Guide text is
# CapHive-written; it is still passed as data.
module JarvisGuideSearch
  MAX_PASSAGES = 3
  MAX_CHARS = 1_500
  NOT_FOUND_WORDS = "nothing found in the user guides"
  KEYWORDS_REQUIRED = "keywords are required"
  KEYWORDS_MAX = 200
  LINK = %r{\A/user_guides/[A-Za-z0-9_\-/]+(#[A-Za-z0-9_-]+)?\z}
  FAQ_HEADER = /^--- FAQ \d+: (?<title>.+?) \((?<url>\S+)\) ---$/
  PASSAGE_HEADER = /^--- Result \d+: (?<file>\S+) \(line (?<line>\d+)\) ---$/

  Passage = Struct.new(:title, :url, :text, keyword_init: true)

  module_function

  # @param keywords [String]
  # @return [String, nil] why the keywords are no good, nil when they are fine
  def check(keywords)
    text = keywords.to_s.strip
    return KEYWORDS_REQUIRED if text.empty?

    "keywords are too long (at most #{KEYWORDS_MAX} characters)" if text.length > KEYWORDS_MAX
  end

  # @return [Hash] { "data" => what the model gets, "rows" => [], "words" => a sentence when nothing was found, "screen_html" =>, "slot" => }
  def call(keywords)
    passages = passages_for(keywords).first(MAX_PASSAGES)
    return not_found if passages.empty?

    # on_screen tells the model what the card actually shows, so it never says "the steps are on screen" over a paragraph (review,
    # 2026-12-18: "How do I reissue a call notice?" drew the Call Notice Agent introduction, and Jarvis said "The first step is on screen")
    on_screen = numbered_steps(passages.first.text).size > 1 ? "numbered steps from the first passage" : "a paragraph from the first passage, no steps"
    data = { "on_screen" => on_screen,
             "passages" => passages.map { |passage| { "guide" => passage.title, "link" => passage.url, "text" => passage.text.truncate(MAX_CHARS) } } }
    { "data" => data, "rows" => [], "screen_html" => card(passages.first), "slot" => "table" }
  end

  def not_found
    { "data" => {}, "rows" => [], "words" => NOT_FOUND_WORDS, "screen_html" => ApplicationController.render(partial: "jarvis/guide_card", locals: { passage: nil, steps: [] }), "slot" => "table" }
  end

  # The search tool's text answer, taken apart: FAQ entries first, then guide passages
  def passages_for(keywords)
    text = SearchUserGuidesTool.new.execute(keywords: keywords.to_s.strip).to_s
    return [] if text.start_with?("No matching guides", "Please provide")

    blocks = text.split(/^(?=--- (?:FAQ|Result) )/).filter_map do |block|
      header, body = block.split("\n", 2)
      if (faq = FAQ_HEADER.match(header.to_s))
        Passage.new(title: faq[:title], url: safe_link(faq[:url]), text: faq_text(body.to_s))
      elsif (found = PASSAGE_HEADER.match(header.to_s))
        Passage.new(title: guide_title(found[:file]), url: safe_link(passage_link(found[:file])), text: body.to_s.strip)
      end
    end
    blocks.reject { |passage| passage.text.blank? }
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
