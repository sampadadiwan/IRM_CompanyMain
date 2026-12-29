# frozen_string_literal: true

# Finds the SECTIONS of the user guides that answer a question, whole: a heading with its steps, or one FAQ question with its answer.
#
# Why it exists (Dec 27, 2026): SearchUserGuidesTool returns five lines either side of a matching line. That cut steps in half, and it counted
# every word the same, so "fund" weighed as much as "clone". Jarvis searched up to six times for one answer. Here a rare word weighs more than
# a common one (BM25), a word in the heading more than one in the text, and the section comes back complete.
#
# The words are GuideSearch's own: its filler words, its stems and the same synonyms.
class GuideSectionSearch
  GUIDES_DIR = SearchUserGuidesTool::GUIDES_DIR
  # Small sections under one heading are joined up to this size, so a heading comes with its steps
  JOIN_UP_TO = 1_400
  # A longer section is given in parts of about this size, each under its own heading: past 1,500 characters the reader's copy is cut
  PART_SIZE = 1_400
  # Lists of links: they hold every word of the guide and answer nothing
  NO_ANSWER = /\A(table of contents|contents|related guides|see also)\b/i
  # One guide may not crowd out the others
  MAX_PER_GUIDE = 3
  # What a word is worth by where it stands
  IN_HEADING = 3.0
  IN_PATH = 1.5
  IN_TEXT = 1.0
  # The guide itself is about it: "deal" in the Deals guide, against a passing mention in another
  IN_GUIDE = 2.0
  # Said in every guide's own terms, so a word there says little about what the guide is for
  ABOUT_OTHERS = /jarvis_voice|test_guide|changelog|legacy|support_agents/
  ABOUT_OTHERS_WEIGHT = 0.6
  # A word found only through a synonym counts for less than the word typed
  BY_SYNONYM = 0.7
  # BM25's length correction: how much a long section must earn its place
  LENGTH_WEIGHT = 0.4
  # "auditor" and "audit", "allocation" and "allocate": endings GuideSearch.stem leaves on. What remains must still be a word's worth
  ENDINGS = /(ations?|ators?|ions?|ors?|ers?|ments?|ate)\z/
  QUESTION_LINE = /\A\s*\*\*([^*]+\?)\*\*\s*\z/
  HEADING_LINE = /\A(\#{1,6})\s+(.+)/

  # @!attribute path [String] the headings above it: "Deals > Creating a deal"
  Section = Struct.new(:file, :line, :path, :heading, :text, :faq, :guide_words, :heading_words, :path_words, :text_words, keyword_init: true)

  class << self
    # The guides' sections, read once for each process and again when a guide file changes
    # @return [Array<Section>]
    def sections
      files = Dir.glob(GUIDES_DIR.join("**/*.md"))
      stamp = files.map { |file| [file, File.mtime(file)] }
      return @sections if @stamp == stamp

      read = files.flat_map { |file| sections_of(file) }
      @stamp = stamp
      @sections = read
    end

    private

    def sections_of(file)
      name = Pathname.new(file).relative_path_from(Rails.root).to_s
      guide = File.basename(file, ".md").delete_suffix("_user_guide").tr("_", " ")
      join_small(cut(File.readlines(file))).flat_map { |part| in_parts(part) }.filter_map do |part|
        # The product team's open questions read as facts to a user: never quoted
        next if part[:path].any? { |heading| heading.match?(SearchUserGuidesTool::INTERNAL_HEADING) } || part[:path].last.to_s.match?(NO_ANSWER)

        text = part[:lines].join.strip
        next if text.empty?

        *above, heading = part[:path]
        Section.new(file: name, line: part[:line], path: above.join(" > "), heading:, text:, faq: part[:faq],
                    guide_words: guide.downcase, heading_words: heading.to_s.downcase, path_words: above.join(" ").downcase, text_words: text.downcase)
      end
    end

    # One part for each heading and each bold FAQ question
    def cut(lines)
      path = []
      fenced = false
      lines.each_with_index.with_object([]) do |(line, index), parts|
        # A "#" inside a code block is not a heading
        fenced = !fenced if line.start_with?("```")
        if !fenced && (found = line.match(HEADING_LINE))
          path = [*path.first(found[1].size - 1), plain(found[2])]
          parts << { path:, line: index + 1, lines: [], faq: false }
        elsif !fenced && (question = line[QUESTION_LINE, 1])
          parts << { path: [*path, plain(question)], line: index + 1, lines: [], faq: true }
        else
          parts << { path:, line: index + 1, lines: [], faq: false } if parts.empty?
          parts.last[:lines] << line
        end
      end
    end

    # "How to share" with three short sub-headings is one answer: they are joined under it while they fit. An FAQ answer stands alone
    def join_small(parts)
      parts.each_with_object([]) do |part, joined|
        before = joined.last
        under = before && !part[:faq] && !before[:faq] && part[:path].size > before[:path].size && part[:path].first(before[:path].size) == before[:path]
        if under && before[:lines].sum(&:size) + part[:lines].sum(&:size) <= JOIN_UP_TO
          before[:lines].push("**#{part[:path].last}**\n", *part[:lines])
        else
          joined << part.merge(lines: part[:lines].dup)
        end
      end
    end

    # A long section as several, cut between paragraphs and never inside a table or a list
    def in_parts(part)
      return [part] if part[:lines].sum(&:size) <= PART_SIZE * 1.3

      paragraphs = part[:lines].slice_when { |before, _| before.strip.empty? }.to_a
      paragraphs.each_with_object([[]]) { |lines, parts| parts.last.sum(&:size) + lines.sum(&:size) > PART_SIZE && parts.last.any? ? parts << lines.dup : parts.last.concat(lines) }
                .map { |lines| part.merge(lines:) }
    end

    def plain(heading) = heading.gsub(/[*_`]|\{#.*\}/, "").strip
  end

  # @param key [String] "fund_ledger_user_guide:250", as `key` gives it
  # @return [Section, nil] the section that starts there
  def self.at(key)
    file, line = key.to_s.strip.split(":")
    sections.find { |section| section.line == line.to_i && File.basename(section.file, ".md") == file }
  end

  def self.key(section) = "#{File.basename(section.file, '.md')}:#{section.line}"

  # The other headings of one guide, in its own order: where to look when the words of the question are not the guide's
  # @return [Array<Section>]
  def self.beside(section) = sections.select { |other| other.file == section.file && !other.faq }.uniq { |other| [other.line, other.heading] }

  # @param keywords [String]
  # @param limit [Integer]
  # @return [Array<Section>] best first; [] when no section holds enough of the words
  def call(keywords, limit: 5, each_guide: MAX_PER_GUIDE)
    terms = GuideSearch.terms(keywords)
    return [] if terms.empty?

    # A guide whose FAQs live in FAQ Manager: its file copy may be old, and GuideSearch already searches the live one
    managed = FaqEntry.published.distinct.pluck(:guide_key).to_set
    pool = self.class.sections.reject { |section| section.faq && managed.include?(section.file.delete_prefix("docs/user_guides/").delete_suffix(".md")) }
    ranked(pool, terms).then { |sections| spread(sections, limit, each_guide) }
  end

  private

  def ranked(pool, terms)
    expansions = GuideSearchSynonym.expansions
    typical = pool.sum { |section| section.text.size } / [pool.size, 1].max.to_f
    points = Hash.new(0.0)
    met = Hash.new(0)
    terms.each do |term|
      found = matches(pool, [stem(term)], expansions.fetch(term, []).map { |word| GuideSearch.stem(word) })
      # A word in a few sections names the subject; one in half of them says little
      rare = Math.log(1 + ((pool.size - found.size + 0.5) / (found.size + 0.5)))
      found.each do |section, worth|
        length = 1 - LENGTH_WEIGHT + (LENGTH_WEIGHT * section.text.size / typical)
        points[section] += rare * worth / (worth + length) * 2
        met[section] += 1
      end
    end
    # Two sections with one rare word each: the one that also holds the other words is the better answer
    points.sort_by { |section, score| [-(score * (0.5 + (0.5 * met[section] / terms.size)) * (section.file.match?(ABOUT_OTHERS) ? ABOUT_OTHERS_WEIGHT : 1)), section.file, section.line] }.map(&:first)
  end

  def stem(word)
    short = GuideSearch.stem(word)
    shorter = short.sub(ENDINGS, "")
    shorter.size >= 5 ? shorter : short
  end

  # { section => what this word is worth there }
  def matches(pool, typed, others)
    pool.each_with_object({}.compare_by_identity) do |section, found|
      worth = [worth(section, typed), worth(section, others) * BY_SYNONYM].max
      found[section] = worth if worth.positive?
    end
  end

  def worth(section, words)
    return 0.0 if words.empty?

    (words.any? { |word| section.heading_words.include?(word) } ? IN_HEADING : 0) + (words.any? { |word| section.path_words.include?(word) } ? IN_PATH : 0) +
      (words.any? { |word| section.text_words.include?(word) } ? IN_TEXT : 0) + (words.any? { |word| section.guide_words.include?(word) } ? IN_GUIDE : 0)
  end

  def spread(sections, limit, most)
    each_guide = Hash.new(0)
    sections.lazy.select { |section| (each_guide[section.file] += 1) <= most }.first(limit)
  end
end
