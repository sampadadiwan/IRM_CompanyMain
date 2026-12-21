# frozen_string_literal: true

require "zip"

# A document's text, page by page, for a lookup that quotes from it (PortfolioDocumentPassages). PDF and plain text are read by DocumentTextPages;
# Word and PowerPoint are read here, since board packs and IC notes are often one of those.
#
# nil means the document could not be read (a scan with no text, a spreadsheet, a damaged or very large file). The caller must say so: "the words are
# not in it" and "I could not open it" are different answers.
class AssistantDocumentText
  OFFICE = { ".docx" => %r{\Aword/document\.xml\z}, ".pptx" => %r{\Appt/slides/slide(\d+)\.xml\z} }.freeze
  # One line of text in either format: a paragraph of Word (w:p) or of a slide (a:p)
  PARAGRAPH = "//*[local-name()='p'][.//*[local-name()='t']]"
  MAX_FILE_BYTES = 30.megabytes
  # An office file is a zip: a small one can unpack to gigabytes, so what one part may unpack to is capped
  MAX_PART_BYTES = 10.megabytes
  MAX_SLIDES = 60

  # @param document [Document]
  # @return [Array<String>, nil] the text of each page or slide (a Word file is one page), or nil when it could not be read
  def self.call(document)
    return if document.file_data.blank? || document.file.size.to_i > MAX_FILE_BYTES

    extension = File.extname(document.file.original_filename.to_s).downcase
    pages = OFFICE.key?(extension) ? office(document, OFFICE.fetch(extension)) : DocumentTextPages.call(document)
    pages.presence if pages.to_a.any?(&:present?)
  rescue StandardError => e
    Rails.logger.warn("[AssistantDocumentText] document #{document.id}: #{e.class}")
    nil
  end

  def self.office(document, wanted)
    document.file.open do |io|
      # Without a block: open_buffer given one answers with the buffer, not with what the block returned
      zip = Zip::File.open_buffer(StringIO.new(io.read))
      # slide10 comes after slide2
      parts = zip.entries.select { |entry| entry.name.match?(wanted) && entry.size <= MAX_PART_BYTES }.sort_by { |entry| entry.name[/\d+/].to_i }
      parts.first(MAX_SLIDES).map { |entry| text_of(entry.get_input_stream.read(MAX_PART_BYTES).to_s) }
    end
  end
  private_class_method :office

  # Paragraphs, with an empty line between them as in the text of a PDF. No network and no entities: the file comes from outside
  def self.text_of(xml)
    Nokogiri::XML(xml, &:nonet).xpath(PARAGRAPH).map { |line| line.xpath(".//*[local-name()='t']").map(&:text).join }.compact_blank.join("\n\n")
  end
  private_class_method :text_of
end
