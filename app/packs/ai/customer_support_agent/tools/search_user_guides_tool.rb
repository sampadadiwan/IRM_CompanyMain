# frozen_string_literal: true

# Keyword search over FM-facing user guides stored as Markdown files in docs/user_guides/.
# Returns matching passages with file paths and line numbers. Records hit/miss on the
# message for guide gap tracking (Module 8).
#
# @see FmCsChatProvider
class SearchUserGuidesTool < RubyLLM::Tool
  description "Search the platform user guides for information about how to use CapHive features. " \
              "Pass one or more keywords. Returns matching passages from the guides with file names. " \
              "Use this tool FIRST before attempting a SQL query when the user asks a 'how to' question."

  parameter :keywords,
            type: :string,
            description: 'Space-separated search keywords (e.g. "capital call create")',
            required: true

  GUIDES_DIR = Rails.root.join("docs/user_guides").freeze
  # FAQ entries and passages together. The FAQ entries come first, so a search with five of them adds three passages.
  MAX_RESULTS = 8
  # A single guide may not crowd out every other guide from the result list.
  MAX_RESULTS_PER_FILE = 3
  CONTEXT_LINES = 5

  # UI vocabulary vs guide vocabulary. The screens call an Investor a "Stakeholder", so a
  # keyword in either vocabulary must also match the other, both in passages and in filenames.
  # The other rows cover words users type that the guides spell differently: industry jargon
  # ("drawdown", "LP") and spelling variants
  # ("2FA", "esign"). Values are matched as stems, so a multi-word value such as "form type"
  # still finds "Form Types".
  SYNONYMS = {
    "stakeholder" => %w[investor],
    "stakeholders" => %w[investors],
    "investor" => %w[stakeholder],
    "investors" => %w[stakeholders],
    "lp" => ["investor", "stakeholder", "limited partner"],
    "lps" => ["investors", "stakeholders", "limited partners"],
    "drawdown" => ["capital call"],
    "drawdowns" => ["capital calls"],
    "payout" => %w[distribution],
    "payouts" => %w[distributions],
    "folio" => %w[commitment],
    "folios" => %w[commitments],
    # LP vocabulary: a "contribution" (or "subscription") agreement or template is the commitment
    # agreement / Commitment Template.
    "contribution" => %w[commitment],
    "contributions" => %w[commitments],
    "subscription" => %w[commitment],
    "subscriptions" => %w[commitments],
    "docgen" => ["generate documents", "document template"],
    # Same record, two names: the screens say "Stakeholder User", the model is InvestorAccess.
    # Multi-word keys only take effect in Elasticsearch (the database fallback splits on words).
    "investor access" => ["stakeholder user"],
    "stakeholder user" => ["investor access"],
    "investor accesses" => ["stakeholder users"],
    "stakeholder users" => ["investor accesses"],
    # Custom notifications are what users call email or notification templates.
    "email template" => ["custom notification"],
    "notification template" => ["custom notification"],
    "email templates" => ["custom notifications"],
    "adhock" => %w[adhoc],
    # E-sign signers: users say "signer"/"trustee"; templates use signatory labels.
    "signer" => %w[signatory],
    "signers" => %w[signatories],
    "trustee" => ["signatory", "other signer"],
    "esign" => %w[e-sign e-signature signature signatory],
    "2fa" => ["two-factor", "two factor", "two_factor"],
    "mfa" => ["two-factor", "two factor", "multi-factor"],
    "otp" => %w[two-factor authenticator],
    "esignature" => %w[e-signature signature],
    "esignatures" => %w[e-signatures signatures],
    "login" => ["sign in", "sign-in", "access"],
    # An investor's contact person is a "Stakeholder User" on screen
    "contact" => ["stakeholder user"],
    "contacts" => ["stakeholder users"],
    # Commitment not called yet: the guides and screens say "uncalled"
    "unfunded" => %w[uncalled],
    "undrawn" => %w[uncalled],
    "unpaid" => %w[outstanding],
    # A button that cannot be clicked, and the file an import takes: the guides use both words for each
    "greyed" => %w[disabled],
    "grayed" => %w[greyed disabled],
    "disabled" => %w[greyed],
    "excel" => %w[spreadsheet xlsx],
    "spreadsheet" => %w[excel xlsx],
    "soa" => ["investor statement", "statement of account"],
    "wire" => %w[remittance payment],
    "wires" => %w[remittances payments],
    "employee" => %w[user],
    "employees" => %w[users],
    "navigate" => ["where to find it", "sidebar", "menu"],
    "find" => ["where to find it", "sidebar", "menu"],
    "where" => ["where to find it", "sidebar", "menu"]
  }.freeze

  # Filler words stripped from the question; kept here for the step definitions that reference it.
  STOP_WORDS = GuideSearch::STOP_WORDS

  # Lines that rank like headings even though they do not start with "#": the bold-only
  # question line of an FAQ entry ("**How do I create a capital call?**") and the
  # "> **Where to find it:**" navigation box under every guide intro. Both are the lines a
  # "how to" question is most likely to be answered by, so they get the heading boost.
  HEADING_LIKE = /\A\s*(#|\*\*[^*]+\*\*\s*\z|>\s*\*\*Where to find it)/i

  # A guide section written for the product team: options weighed and questions still open, not how CapHive works.
  # Quoted to a user, an open question reads as a fact, so the passage search skips it.
  INTERNAL_HEADING = /\A[\d.\s]*Business Decisions & Open Questions/i

  # @param keywords [String] space-separated search terms
  # @return [String] matching FAQ entries and guide passages, or a no-results message
  def execute(keywords:)
    Rails.logger.info "[SearchUserGuidesTool] Called with keywords: #{keywords}"

    terms = search_terms(keywords)
    return "Please provide at least one search keyword." if terms.empty?

    faq = GuideSearch.new.call(keywords)
    matches = search_files(terms, limit: MAX_RESULTS - faq.hits.size)
    @last_strong_faqs = faq.hits.map(&:strong)
    record_search(terms, faq, matches)

    Rails.logger.info "[SearchUserGuidesTool] #{faq.hits.size} FAQ (#{faq.backend}) + #{matches.size} passages for: #{terms.join(', ')}"
    matches.each { |m| Rails.logger.info "[SearchUserGuidesTool]   -> #{m[:file]}:#{m[:line]}" }

    if faq.hits.empty? && matches.empty?
      return "No matching guides found for: #{keywords}. Consider rephrasing or asking " \
             "the user to clarify their question."
    end

    [format_faq_hits(faq.hits), (format_matches(matches, terms) if matches.any?)].compact_blank.join("\n")
  end

  # @return [Boolean] whether any search this turn found a FAQ entry or passage
  def guide_search_hit?
    @guide_search_hit || false
  end

  # @return [Boolean] whether this tool was called at least once
  def searched?
    @searched_terms.present?
  end

  # @return [Hash] attributes for the assistant AgentChatMessage of this turn
  def message_attributes
    {
      guide_search_hit: guide_search_hit?,
      guide_search_strong_hit: @guide_search_strong_hit || false,
      guide_search_terms: @searched_terms.uniq.join(" ").truncate(255, omission: ""),
      tool_calls_summary: { "guide_search" => @search_log }
    }
  end

  # @return [Array<Boolean>] for each FAQ entry of the last search, in order, whether it is a strong match
  def last_strong_faqs
    @last_strong_faqs || []
  end

  # @return [Array<Hash>] files and passages from the last search, for tool_calls_summary
  def last_search_results
    @last_search_results || []
  end

  private

  # @param keywords [String]
  # @return [Array<String>] distinct keywords with punctuation and filler words removed
  #   (falls back to the filler words if nothing else was given)
  def search_terms(keywords)
    GuideSearch.terms(keywords)
  end

  # Accumulates across calls in one turn: the agent may search several times before answering.
  def record_search(terms, faq, matches)
    strong_passage = matches.any? { |m| m[:heading] && m[:term_hits] >= (terms.size * GuideSearch::STRONG_MATCH_RATIO).ceil }
    @searched_terms = (@searched_terms || []) + terms
    @guide_search_hit ||= faq.hits.any? || matches.any?
    @guide_search_strong_hit ||= faq.strong? || strong_passage
    (@search_log ||= []) << {
      "terms" => terms, "backend" => faq.backend.to_s,
      "faq" => faq.hits.map { |h| { "id" => h.entry_id, "score" => h.score.round(3), "strong" => h.strong } },
      "passages" => matches.map { |m| "#{m[:file]}:#{m[:line]}" }
    }
  end

  # @param hits [Array<GuideSearch::Hit>]
  # @return [String]
  def format_faq_hits(hits)
    return "" if hits.empty?

    lines = ["Found #{hits.size} FAQ entr#{hits.size == 1 ? 'y' : 'ies'}. Quote the answer and link its URL when it answers the question.\n"]
    hits.each_with_index do |hit, idx|
      lines << "--- FAQ #{idx + 1}: #{hit.guide_title} (#{hit.url}) ---"
      lines << "Q: #{hit.question}"
      lines << "A: #{hit.answer}"
      lines << ""
    end
    lines.join("\n")
  end

  # Guides whose FAQs live in FAQ Manager: their Markdown FAQ sections are skipped by the
  # passage search so the chatbot never quotes a stale copy of an answer.
  #
  # @return [Set<String>] guide keys
  def database_faq_guides
    @database_faq_guides ||= FaqEntry.published.distinct.pluck(:guide_key).to_set
  end

  # Ranks passages by how many distinct keywords they contain (a passage matching every
  # keyword beats one matching a single common word like "create"), then by keywords in the
  # guide's filename, then headings (and the heading-like FAQ question and "Where to find it"
  # lines, see HEADING_LIKE) before body text, then by keywords on the matched line, then by
  # keywords on the matched line spelled as typed rather than as a synonym (so for "create
  # stakeholder", "Creating a Stakeholder" beats "a KYC the investor created"). Still equal: the guide
  # whose name is mostly the keywords ("capital calls" before "call notice agent"), then the passage that
  # repeats them most. The file name and line only keep the order stable.
  #
  # @param terms [Array<String>] search keywords
  # @param limit [Integer] maximum passages to return
  # @return [Array<Hash>] matched file/line/snippet triples
  def search_files(terms, limit: MAX_RESULTS)
    term_patterns = terms.map { |t| term_pattern(t) }
    # The keyword itself, in any inflection, without its synonyms
    literal_patterns = terms.map { |t| GuideSearch.term_pattern(t, {}) }
    any_term = Regexp.union(term_patterns)
    results = []

    Dir.glob(GUIDES_DIR.join("**/*.md")).each do |file_path|
      relative_path = Pathname.new(file_path).relative_path_from(Rails.root).to_s
      # Underscores become spaces so a multi-word synonym ("capital call") matches
      # "capital_calls_user_guide" the same way it matches the prose.
      filename = File.basename(file_path, ".md").tr("_", " ")
      filename_hits = term_patterns.count { |p| filename.match?(p) }
      # Share of the guide's name the keywords account for, "user guide" aside
      filename_share = filename_hits.fdiv([filename.delete_suffix(" user guide").split.size, 1].max)

      lines = File.readlines(file_path)
      skipped = skipped_lines(lines, guide_key: relative_path.delete_prefix("docs/user_guides/").delete_suffix(".md"))
      last_matched_line = -100
      lines.each_with_index do |line, idx|
        next if skipped.include?(idx)
        next unless line.match?(any_term)
        next if idx - last_matched_line <= CONTEXT_LINES * 2

        snippet = extract_context(lines, idx, skipped)
        results << {
          file: relative_path,
          line: idx + 1,
          snippet: snippet,
          filename_hits: filename_hits,
          filename_share: filename_share,
          repeats: snippet.scan(any_term).size,
          term_hits: term_patterns.count { |p| snippet.match?(p) },
          line_hits: term_patterns.count { |p| line.match?(p) },
          literal_line_hits: literal_patterns.count { |p| line.match?(p) },
          heading: line.match?(HEADING_LIKE)
        }
        last_matched_line = idx
      end
    end

    ranked = results.sort_by do |r|
      [-r[:term_hits], -r[:filename_hits], r[:heading] ? 0 : 1, -r[:line_hits], -r[:literal_line_hits],
       -r[:filename_share], -r[:repeats], r[:file], r[:line]]
    end
    per_file = Hash.new(0)
    ranked.select { |r| (per_file[r[:file]] += 1) <= MAX_RESULTS_PER_FILE }
          .first([limit, 0].max)
          .tap { |r| @last_search_results = r }
  end

  # The lines of a guide the passage search may not quote: the sections for the product team, and the FAQ section
  # of a guide whose FAQs live in FAQ Manager (database_faq_guides).
  #
  # @param lines [Array<String>]
  # @param guide_key [String]
  # @return [Set<Integer>] zero-based line numbers
  def skipped_lines(lines, guide_key:)
    headings = [INTERNAL_HEADING]
    headings << WithGuideRendering::FAQ_HEADING if database_faq_guides.include?(guide_key)
    level = nil
    lines.each_index.select { |idx| level = skipped_section_level(lines[idx], level, headings) }.to_set
  end

  # @param line [String]
  # @param current [Integer, nil] level of the skipped section's heading we are inside, if any
  # @param headings [Array<Regexp>] the headings that start a skipped section
  # @return [Integer, nil] that heading's level while inside the section (its sub-headings included), nil outside
  def skipped_section_level(line, current, headings)
    heading = line.match(/\A(#+)\s+(.*)/)
    return current unless heading

    level = heading[1].size
    # A sub-heading keeps the section's own level, so the section ends where the guide's next section starts
    return current if current && level > current
    return level if headings.any? { |pattern| heading[2].strip.match?(pattern) }

    nil
  end

  # @param term [String] one keyword
  # @return [Regexp] matches the keyword or any of its synonyms, case-insensitively, in any
  #   inflection ("create" also matches "Creating"/"created"; "calls" also matches "call")
  #   Synonyms are the built-in SYNONYMS plus the ops-managed GuideSearchSynonym rules.
  def term_pattern(term)
    @expansions ||= GuideSearchSynonym.expansions
    GuideSearch.term_pattern(term, @expansions)
  end

  # @param lines [Array<String>] all lines in the file
  # @param match_idx [Integer] zero-based index of the matching line
  # @param skipped [Set<Integer>] lines that may not be quoted, even as the context of a match beside them
  # @return [String] the matching line plus surrounding context
  def extract_context(lines, match_idx, skipped)
    start_idx = [match_idx - CONTEXT_LINES, 0].max
    end_idx = [match_idx + CONTEXT_LINES, lines.size - 1].min
    (start_idx..end_idx).reject { |idx| skipped.include?(idx) }.map { |idx| lines[idx].rstrip }.join("\n")
  end

  # @param matches [Array<Hash>]
  # @param terms [Array<String>]
  # @return [String] formatted results for the LLM
  def format_matches(matches, terms)
    lines = ["Found #{matches.size} matching passage(s) for: #{terms.join(', ')}\n"]

    matches.each_with_index do |match, idx|
      lines << "--- Result #{idx + 1}: #{match[:file]} (line #{match[:line]}) ---"
      lines << match[:snippet]
      lines << ""
    end

    lines.join("\n")
  end
end
