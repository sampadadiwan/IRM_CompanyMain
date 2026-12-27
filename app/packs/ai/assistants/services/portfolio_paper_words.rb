# frozen_string_literal: true

# How the text of a company's paper is taken apart, for the lookups that pick sentences out of it by their wording: PortfolioPromises (one
# company) and PortfolioBoardRequests (all of them). One rule for what a request of the board is, so that both name the same ones.
module PortfolioPaperWords
  REQUEST = /\b(?:management|the founders?|the ceo|the company) (?:was|were|is|has been) (?:asked|requested|directed) to\b|\b(?:asked|requested|directed) (?:the )?(?:management|founders?|company|ceo) (?:to|for)\b/i
  NUMBERED = /\A\d+\.\s+\S/
  BULLET = /\A\s*[•·▪◦*–-]\s+/
  # What a deck, a letter and an outlook slide put between the same two halves of one plan
  JOINING = %w[to address and the a of].freeze

  private

  # Every block of a paper. A sentence cut in two by the end of a page, or by a gap in the PDF, is put back together: "costs rising faster than" and
  # "revenue; losses widening" were counted as two requests, each asked at half the meetings
  # @param pages [Array<String>]
  def paper_blocks(pages)
    pages.flat_map { |page| blocks(page) }.each_with_object([]) do |block, found|
      last = found.last
      cut = last && !last[:bullet] && !last[:heading] && !block[:bullet] && last[:text].match?(/[a-z,;]\z/) && block[:text].match?(/\A[a-z]/)
      cut ? last[:text] = "#{last[:text]} #{block[:text]}" : found << block
    end
  end

  # Paragraphs, points and headings, each whole. The text of a PDF breaks at every line's end, and a point's next line is indented
  def blocks(page)
    page.to_s.split(/\n\s*\n/).flat_map do |chunk|
      chunk.lines.map(&:rstrip).compact_blank.each_with_object([]) do |line, found|
        bullet = line.match?(BULLET)
        text = line.sub(BULLET, "").squish
        found << { text:, bullet:, heading: line.match?(NUMBERED) && !text.end_with?(".") } and next if bullet || line.match?(NUMBERED) || !joins?(found.last, line)

        found.last[:text] = "#{found.last[:text]} #{text}"
      end
    end
  end

  def joins?(last, line)
    return false if last.nil? || last[:heading]

    last[:bullet] ? line.match?(/\A\s{2,}/) : true
  end

  # Sentence by sentence: the request, without the paragraph around it
  def sentences(block) = block[:text].split(/(?<=[.!?])\s+(?=[A-Z])/)

  # "Menu refresh, to address falling sales" and "Falling sales: Menu refresh" are one plan
  def same_words(words) = (words.downcase.scan(/[a-z0-9%.]+/) - JOINING).map { |word| word.delete_suffix(".") }.uniq.sort
end
