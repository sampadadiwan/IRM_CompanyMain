# frozen_string_literal: true

# Splits a deep answer into the parts the card and the voice use (add-jarvis-slow-brain D42, design ⑦ step 2). It reads the text AFTER
# SupportAssistantAnswerFilter has run (the engine filters before saving), so nothing here ever sees code the filter would remove.
#
#   ## Spoken       2-3 sentences to be read aloud
#   ## Key points   bullets, each ending [c2, c5]            (at most 4 kept)
#   Key figures     "- **Label:** value [c5]" bullets        (at most 5 kept)
#   **Verdict:** words [c3]
#
# The parser only splits; whether a figure or a point is true is decided by JarvisFigureVerifier / JarvisEvidenceCheck. A missing
# Spoken section becomes "Here's what I found." (the same line JarvisSpokenCheck uses when the script fails its rules).
#
# The access reply (the filter's fixed "You don't have access…" text) is the whole answer on both brains (X324): no figures, no points.
module JarvisDeepAnswer
  FALLBACK_SPOKEN = "Here's what I found."
  MAX_FIGURES = 5
  MAX_POINTS = 4
  REFS = /\[(c\d+(?:\s*,\s*c\d+)*)\]/
  FIGURE_LINE = /\A\s*[-*•]\s*\*\*(?<label>[^*]+?):?\*\*:?\s*(?<value>.+?)\s*(?:#{REFS.source})?\s*\z/
  VERDICT_LINE = JarvisPlaybookVerdict::LINE
  HEADING = /^\#{2,3}\s*(?<name>[^\n]+?)\s*:?\s*$/

  Result = Struct.new(:spoken, :key_points, :key_figures, :verdict, :body, :access_reply, keyword_init: true)

  module_function

  # @param markdown [String] the filtered answer
  # @return [Result] key_points [{ "text", "refs" }], key_figures [{ "label", "value", "refs" }]; body is the answer without Spoken
  def parse(markdown)
    text = markdown.to_s
    return Result.new(spoken: text.strip, key_points: [], key_figures: [], verdict: nil, body: text.strip, access_reply: true) if text.strip == SupportAssistantAnswerFilter::ACCESS_REPLY

    sections = split(text)
    Result.new(spoken: spoken_of(sections["spoken"]), key_points: points_of(sections["key points"]), key_figures: figures_of(text),
               verdict: verdict_of(text), body: body_of(text), access_reply: false)
  end

  # @return [Hash{String => String}] lower-cased heading => its text, up to the next heading
  def split(text)
    parts = {}
    current = nil
    text.each_line do |line|
      if (m = HEADING.match(line.chomp))
        current = m[:name].downcase
        parts[current] = +""
      elsif current
        parts[current] << line
      end
    end
    parts
  end

  def spoken_of(section)
    squished = section.to_s.gsub(/\s+/, " ").strip
    squished.empty? ? FALLBACK_SPOKEN : squished
  end

  def points_of(section)
    bullets(section).filter_map do |line|
      refs = refs_in(line)
      text = line.sub(REFS, "").squish
      { "text" => text, "refs" => refs } unless text.empty?
    end.first(MAX_POINTS)
  end

  # Key figures live under a "Key figures" heading in the answer layout, or as bold-label bullets anywhere
  def figures_of(text)
    section = split(text)["key figures"]
    lines = section ? section.lines : text.lines
    lines.filter_map do |line|
      m = FIGURE_LINE.match(line.chomp)
      next unless m && m[:value].match?(/\d/)

      { "label" => m[:label].squish, "value" => m[:value].sub(REFS, "").squish, "refs" => refs_in(line) }
    end.first(MAX_FIGURES)
  end

  def verdict_of(text)
    m = VERDICT_LINE.match(text)
    m && m[:words].strip.presence
  end

  # The full answer for the card: everything except the Spoken section (it is its own part)
  def body_of(text)
    text.sub(/^\#{2,3}\s*Spoken\b[^\n]*\n.*?(?=^\#{2,3}\s|\z)/m, "").strip
  end

  def bullets(section) = section.to_s.lines.map(&:strip).grep(/\A[-*•]\s+/).map { |l| l.sub(/\A[-*•]\s+/, "") }

  def refs_in(line) = line.scan(REFS).flatten.flat_map { |s| s.split(",").map(&:strip) }.uniq
end
