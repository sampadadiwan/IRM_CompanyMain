# ⑨ Checks what the AI says it read against the document itself: is the sentence really there, on which page, and does it
# hold the figure? Pure: takes the pages' text, returns values. A quote that isn't there means its proposal is dropped.
# Worked examples H-GC, H-GD, X-GB — openspec/changes/debt-fund-management/phase9-agents.md#43-loan-covenants-loancovenantsagent-one-loan-and-one-document-per-run
class LoanDocumentQuotes
  # Shorter ones, such as "3.8x", could be found anywhere
  MIN_LENGTH = 10
  SCALES = { "hundred" => 100, "thousand" => 1_000, "lakh" => 100_000, "lac" => 100_000, "lakhs" => 100_000, "lacs" => 100_000, "crore" => 10_000_000, "crores" => 10_000_000, "cr" => 10_000_000,
             "million" => 1_000_000, "mn" => 1_000_000, "billion" => 1_000_000_000, "bn" => 1_000_000_000 }.freeze
  NUMBER = /(?<sign>-|−|\()?(?<![\d.,])(?<digits>(?>\d[\d,]*(?:\.\d+)?))(?:\s*(?<scale>#{SCALES.keys.join('|')})\b\.?)?\s*(?<unit>x|%|times)?\s*(?<close>\))?/i

  # Spaces, line breaks, case and typographic marks differ between a PDF's text and a copy of it; letters and digits don't
  def self.plain(text)
    text.to_s.unicode_normalize(:nfkc).downcase.gsub(/[‘’‛`´]/, "'").gsub(/[“”„]/, '"').gsub(/[‐‑‒–—−]/, "-").gsub(/[[:space:]\u00AD\u200B]+/, "")
  end

  # The figures written in a text: "3.5 times" → 3.5, "₹5 crore" → 50000000, "(2.1)x" → -2.1
  def self.numbers(text)
    found = []
    text.to_s.unicode_normalize(:nfkc).scan(NUMBER) do
      match = Regexp.last_match
      value = BigDecimal(match[:digits].delete(",")) * (match[:scale] ? SCALES.fetch(match[:scale].downcase) : 1)
      # A dash between two figures is a range, not a minus
      minus = (match[:sign] == "(" && match[:close]) || (match[:sign].in?(%w[- −]) && !match.pre_match.match?(/\d\z/))
      found << (minus ? -value : value)
    end
    found
  end

  def self.holds?(text, value) = numbers(text).include?(value)

  # @param pages [Array<Array(Integer | nil, String)>] page number and text; Word files have no page numbers
  def initialize(pages)
    @text = +""
    # Where each page starts, so a sentence that runs over to the next page is found too
    @starts = pages.map do |number, text|
      start = @text.length
      @text << self.class.plain(text)
      [start, number]
    end
  end

  # @return [Array(Boolean, Integer | nil)] whether the quote is in the document, and the page it starts on
  def find(quote)
    wanted = self.class.plain(quote)
    at = @text.index(wanted) if wanted.length >= MIN_LENGTH
    at ? [true, @starts.rfind { |start, _| start <= at }.last] : [false, nil]
  end

  # Is this date written anywhere in the document, in one of the usual ways?
  def date?(date)
    month = Date::MONTHNAMES[date.month].downcase
    short = month.first(3)
    day = date.day
    @dates ||= @text.gsub(/(\d)(?:st|nd|rd|th)(?=\W|of|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)/, '\1')
    names = [month, short].flat_map { |m| ["#{day}#{m}#{date.year}", "#{day}#{m},#{date.year}", "#{day}-#{m}-#{date.year}", "#{day}of#{m}#{date.year}", "#{m}#{day},#{date.year}", "#{m}#{day}#{date.year}"] }
    figures = ["/", "-", "."].flat_map { |s| [[day, date.month], [date.month, day]].flat_map { |a, b| [[a, b, date.year].join(s), [a, b].map { |n| n.to_s.rjust(2, "0") }.push(date.year).join(s)] } }
    [*names, *figures, date.iso8601].any? { |text| @dates.match?(/(?<!\d)#{Regexp.escape(text)}(?!\d)/) }
  end
end
