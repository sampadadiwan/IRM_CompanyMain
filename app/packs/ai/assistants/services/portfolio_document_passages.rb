# frozen_string_literal: true

# What a portfolio company's papers say about something: the IC note, board minutes, quarterly updates (find_in_company_documents).
#
# Why it exists (Dec 21, 2026): "why did EBITDA fall?" is answered in the board minutes far more often than in the figures, and Jarvis could list
# the documents but not read one.
#
# The passages go to the AI model that is talking (for Jarvis, Google's Gemini), so as little as possible leaves:
#   - only documents of ONE company the user names, filed on it or on its KPI reports
#   - only documents this user may open (DocumentPolicy#show?), and none of anybody else's
#   - only the few short passages that hold the words asked for, never a whole file
# Nothing is stored: the text is read from the file and dropped.
class PortfolioDocumentPassages
  include AssistantDocumentAccess
  include PortfolioCompanyPapers

  MAX_DOCUMENTS = 12
  MAX_PASSAGES = 6
  MAX_FROM_ONE = 2
  PASSAGE_LENGTH = 600
  MAX_WORDS = 8

  # @param words [Array<String>] what to look for, e.g. ["EBITDA", "margin", "lease"]
  # @param document_name [String, nil] only documents with this in their name, e.g. "IC Note"
  # @param as_of [String, nil] only documents filed with the KPI report of this period end (YYYY-MM-DD)
  def initialize(user:, portfolio_company_id:, words:, document_name: nil, as_of: nil)
    @user = user
    @company_id = portfolio_company_id
    @words = Array(words).map { |word| word.to_s.squish.downcase }.reject { |word| word.length < 2 }.uniq.first(MAX_WORDS)
    @document_name = document_name.to_s.squish.presence
    @as_of = as_of.presence
  end

  # @return [Array<Hash>, Hash] the passages, best first, or { error: }
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return { error: "Name at least one word to look for, e.g. words: [\"EBITDA\"]." } if @words.empty?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    @period_end = PortfolioCompanyReading.whole_date(@as_of) if @as_of
    documents = readable_documents
    return { error: no_document } if documents.empty?

    found = documents.flat_map { |document| passages(document) }
    return { error: nothing_found(documents) } if found.empty?

    best = best_of(found).map { |passage| passage.except(:order) }
    best.first[:note] = not_searched
    best
  rescue Date::Error
    { error: "as_of must be a date as YYYY-MM-DD." }
  end

  private

  def no_document
    named = " with \"#{@document_name}\" in its name" if @document_name
    period = " for the period to #{I18n.l(@period_end)}: leave as_of out to search its other documents" if @period_end
    "No document you can open is filed for #{@company.investor_name}#{named}#{period}."
  end

  # Sentences before tables of figures: the figures are in the KPI lookups already, and the reason for them is in the words. For "why did EBITDA
  # fall", ranked by words alone, every passage was a row of an annual summary and the board's own explanation was left out (Dec 21, 2026).
  # Then most of the words, then the newer document; and no document fills the answer on its own
  def best_of(found)
    ranked = found.sort_by { |passage| [mostly_figures?(passage[:passage]) ? 1 : 0, -passage[:words_found], passage[:order]] }
    ranked.group_by { |passage| passage[:order] }.flat_map { |_order, same| same.first(MAX_FROM_ONE) }
          .sort_by { |passage| ranked.index(passage) }.first(MAX_PASSAGES)
  end

  # One word in four or more is a number or its unit
  def mostly_figures?(text)
    words = text.split
    words.count { |word| word.match?(/\d|\A(?:rs\.?|cr|crores?|lakhs?|mn|million)\z/i) } * 4 >= words.size
  end

  # What was looked at and what was not: "it is not in the papers" may only be said of papers that were read
  def nothing_found(documents)
    read = documents - unreadable
    words = []
    words << "None of #{@words.join(', ')} is in these documents of #{@company.investor_name}: #{read.map(&:name).join(', ')}." if read.any?
    [*words, not_searched].compact.join(" ")
  end

  def not_searched
    words = []
    words << "Could not be read, so not searched: #{unreadable.map(&:name).join(', ')}." if unreadable.any?
    words << "Only the #{MAX_DOCUMENTS} newest documents were searched: pass as_of for the papers of one period, or document_name for one such as the IC note." if @more
    words.join(" ").presence
  end

  def unreadable = @unreadable ||= []

  # The newest papers of the company, of our investments in it (where IC notes are often filed) and of its KPI reports
  def readable_documents
    scope = filed_papers(period_end: @period_end)
    scope = scope.where("documents.name LIKE ?", "%#{Document.sanitize_sql_like(@document_name)}%") if @document_name
    # folder and owner are read by the policy, for each document
    newest = scope.includes(:folder, :owner).order(created_at: :desc, id: :desc).limit(MAX_DOCUMENTS + 1).to_a
    @more = newest.size > MAX_DOCUMENTS
    visible_documents(newest.first(MAX_DOCUMENTS))
  end

  def passages(document)
    order = (@order = @order.to_i + 1)
    pages = AssistantDocumentText.call(document)
    if pages.nil?
      unreadable << document
      return []
    end
    pages.each_with_index.flat_map do |text, page|
      paragraphs(text).filter_map do |paragraph|
        hits = patterns.count { |pattern| paragraph.match?(pattern) }
        next if hits.zero?

        { document: document.name, as_of: paper_period(document)&.iso8601, page: page + 1, passage: around(paragraph), words_found: hits, note: nil, order:, view_link: "/documents/#{document.id}" }
      end
    end
  end

  # From the start of a word: "margin" finds "margins", and "pat" does not find "compatible". A short name (PAT) must be the whole word, or it
  # finds every "patient" of a clinic company
  def patterns
    @patterns ||= @words.map { |word| /\b#{Regexp.escape(word)}#{'(s|es)?\b' if word.length <= 4}/i }
  end

  # Text from a PDF has a line break at every line's end and an empty line between paragraphs. Short ones (a heading) go with what follows
  def paragraphs(text)
    text.to_s.split(/\n\s*\n/).map(&:squish).compact_blank.each_with_object([]) do |paragraph, joined|
      joined.last && joined.last.length < 120 ? joined[-1] = "#{joined.last} #{paragraph}" : joined << paragraph
    end
  end

  # A long paragraph is cut around the first word found, not from its beginning
  def around(paragraph)
    return paragraph if paragraph.length <= PASSAGE_LENGTH

    at = patterns.filter_map { |pattern| paragraph.index(pattern) }.min.to_i
    from = [at - (PASSAGE_LENGTH / 3), 0].max
    "#{'…' if from.positive?}#{paragraph[from, PASSAGE_LENGTH]}…"
  end
end
