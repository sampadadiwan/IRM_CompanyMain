require "zip"
require "pdf-reader"

# ① Text into numbered sentences, each with the page it is on. A term sheet is a PDF or a Word file; both are read in
# memory and nothing is run from them. Word has no fixed pages, so its sentences carry none.
# Worked examples H42, E37 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermSheetText
  # Shown to the person as it is
  class Unreadable < StandardError
    def initialize(message = "We couldn't read this file. Paste the text, or type the terms") = super
  end

  EXTENSIONS = %w[.pdf .docx].freeze
  MAX_FILE = 10.megabytes
  MAX_PAGES = 40
  MAX_CHARS = 60_000
  # A Word file is a zip: a small one can hold a huge text
  MAX_XML = 20.megabytes
  # A run of text without a full stop is cut, so one "sentence" is never a whole page
  PIECE = /.{1,600}/m
  TIMEOUT = 30.seconds
  # "Rs. 10 cr" and "No. 4" don't end a sentence
  SENTENCE_END = /(?<=[.!?;])(?<!\bRs\.)(?<!\bNo\.)(?<!\bcr\.)(?<!\bi\.e\.)(?<!\be\.g\.)\s+(?=["“(₹$\p{Lu}\p{Digit}])/

  # @return [Array<Hash>] {no, text, page}
  def self.sentences(pages)
    found = pages.flat_map do |page, text|
      lines(text).flat_map { |line| line.split(SENTENCE_END) }.flat_map { |s| s.scan(PIECE) }.map { |s| [page, s.strip] }
    end
    found.reject { |_, text| text.empty? }.map.with_index(1) { |(page, text), no| { "no" => no, "text" => text, "page" => page }.compact }
  end

  # A line that stops mid-sentence is joined to the next one, as a PDF breaks lines at the page's edge
  def self.lines(text)
    text.to_s.lines.map(&:squish).reject(&:empty?).each_with_object([]) do |line, out|
      out.any? && !out.last.match?(/[.!?;:]\z/) && line.match?(/\A\p{Ll}/) ? out.last << " #{line}" : out << +line
    end
  end

  # @return [Array] [page number or nil, text] for each page
  def self.pages(document)
    word_file = File.extname(document.file.original_filename.to_s).casecmp?(".docx")
    pages = Timeout.timeout(TIMEOUT) { document.file.open { |io| word_file ? [[nil, word(io)]] : pdf(io) } }
    # E37: a scan has pages but no text
    raise Unreadable if pages.all? { |_, text| text.strip.empty? }
    raise Unreadable, "This file is too long. Paste the part with the terms" if pages.sum { |_, text| text.length } > MAX_CHARS

    pages
  rescue Unreadable
    raise
  rescue StandardError => e
    # A broken, locked or endless file; the text itself is never logged
    Rails.logger.warn("[LoanTermSheetText] document #{document.id}: #{e.class}")
    raise Unreadable
  end

  def self.pdf(io)
    reader = PDF::Reader.new(StringIO.new(io.read))
    raise Unreadable, "This file is too long. Paste the part with the terms" if reader.page_count > MAX_PAGES

    reader.pages.map { |page| [page.number, page.text.to_s] }
  end

  def self.word(io)
    entry = Zip::File.open_buffer(StringIO.new(io.read)).find_entry("word/document.xml") or raise Unreadable
    # Read at most the limit, whatever size the file claims
    xml = entry.get_input_stream { |stream| stream.read(MAX_XML + 1) }.to_s
    raise Unreadable, "This file is too long. Paste the part with the terms" if xml.bytesize > MAX_XML

    word_lines(Nokogiri::XML(xml) { |config| config.strict.nonet })
  end

  # One line a paragraph, and one line a table row ("Coupon 12%"), in the order they appear
  def self.word_lines(doc)
    ns = { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
    doc.xpath("//w:tr[not(ancestor::w:tr)] | //w:p[not(ancestor::w:tr)]", ns).map do |node|
      paragraphs = node.name == "p" ? [node] : node.xpath(".//w:p", ns)
      paragraphs.map { |paragraph| paragraph.xpath(".//w:t", ns).map(&:text).join }.join(" ")
    end.join("\n")
  end
  private_class_method :lines, :pdf, :word, :word_lines
end
