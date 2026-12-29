# ⑨ The text of a document on a loan, page by page, for the Loan Covenants agent. PDFs and plain text have pages; a Word
# file is one long page without a number. A scan has no text, and is said to be unreadable rather than guessed at.
# Worked examples H-GC, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#43-loan-covenants-loancovenantsagent-one-loan-and-one-document-per-run
module LoanDocumentPages
  EXTENSIONS = %w[.pdf .docx .txt .md].freeze
  # Longer than a term sheet: covenants sit late in an agreement
  MAX_PAGES = 150
  MAX_CHARS = 300_000

  Text = Struct.new(:pages, :cut, keyword_init: true)

  module_function

  # @return [Text, nil] nil when there is nothing to read
  def call(document)
    pages = document.file_data.present? && word?(document) ? LoanTermSheetText.pages(document) : numbered(document)
    return if pages.empty?

    Text.new(pages:, cut: pages.size >= MAX_PAGES || pages.sum { |_, text| text.length } >= MAX_CHARS)
  rescue LoanTermSheetText::Unreadable
    nil
  end

  def readable?(document) = document.file_data.present? && File.extname(document.file.original_filename.to_s).downcase.in?(EXTENSIONS)

  def word?(document) = File.extname(document.file.original_filename.to_s).casecmp?(".docx")

  def numbered(document) = DocumentTextPages.call(document, max_pages: MAX_PAGES, max_chars: MAX_CHARS).map.with_index(1) { |text, number| [number, text] }
end
