# frozen_string_literal: true

require "roo"

# Everything the KPI Report Analyst can read in one document: its text in parts (pages or sheets), and the pages and
# pictures that hold no text, as files for the AI to look at.
#
#   PDF                     — text page by page; scans, picture slides and pages with a large picture are also looked at
#   Word, PowerPoint, .odt… — made into a PDF by LibreOffice first, so they have pages too
#   Excel (.xls as .xlsx)   — every sheet, row by row, each cell with its position; cell comments and text boxes; its
#                             pictures are looked at. A chart is not: the figures it draws are in the cells
#   Images                  — looked at
#   Text, CSV               — as they are
#
# A file that cannot be read raises Unreadable, whose message is shown to the user: "nothing found" and "could not
# open it" are different answers. Limits that leave something out are named in `skipped`, never silent.
#
#   KpiDocumentReader.open(document) { |content| content.parts; content.visuals; content.skipped }
class KpiDocumentReader
  class Unreadable < StandardError; end

  # ref is how the AI names the part in its answer; cells ({ "B14" => "text" }) is for a sheet only
  Part = Struct.new(:ref, :label, :text, :cells)
  # labels: what the attachment holds, in its own page order ("page 3", "page 7")
  Visual = Struct.new(:ref, :path, :labels)
  Content = Struct.new(:parts, :visuals, :skipped)

  MAX_FILE_BYTES = 30.megabytes
  # An office file is a zip: a small one can unpack to gigabytes
  MAX_UNPACKED_BYTES = 300.megabytes
  MAX_PAGES = 80
  MAX_VISUAL_PAGES = 30
  MAX_SHEETS = 30
  MAX_ROWS = 2000
  MAX_CHARS = 300_000
  # A page with less text than this is looked at too: a scan, or a slide that is a title over a chart
  SPARSE_PAGE_CHARS = 100
  # A picture this large (in pixels) may be a chart. The same one on more pages than this is a logo or a background
  LARGE_PICTURE_PIXELS = 120_000
  MAX_PICTURE_REPEATS = 3
  MAX_SHEET_PICTURES = 10

  TO_PDF = %w[.doc .docx .ppt .pptx .odt .odp .rtf].freeze
  TO_XLSX = %w[.xls .ods].freeze
  SHEETS = %w[.xlsx .xlsm].freeze
  TEXT = %w[.txt .md .csv].freeze
  IMAGES = %w[.png .jpg .jpeg].freeze
  # Pictures not every AI model takes as they are
  TO_PNG = %w[.gif .bmp].freeze
  ZIPPED = %w[.docx .pptx .xlsx .xlsm .odt .odp .ods].freeze
  # How an old Office file, and a password-protected new one, begins
  OLE_HEADER = "\xD0\xCF\x11\xE0".b.freeze

  # The files only live inside the block
  def self.open(document)
    Dir.mktmpdir("kpi_document_") { |dir| yield new(document, dir).content }
  end

  def initialize(document, dir)
    @document = document
    @dir = dir
    @extension = File.extname(document.file.original_filename.to_s).downcase
    @skipped = []
  end

  def content
    raise Unreadable, "The file is larger than #{MAX_FILE_BYTES / 1.megabyte} MB. Upload a smaller copy." if @document.file.size.to_i > MAX_FILE_BYTES

    path = download
    parts, visuals = read(path)
    raise Unreadable, "The file has nothing in it to read." if parts.empty? && visuals.empty?

    Content.new(parts, visuals, @skipped)
  end

  private

  # The name on disk is ours: the uploaded name never reaches a command line
  def download
    path = File.join(@dir, "document#{@extension}")
    @document.file.open { |io| IO.copy_stream(io, path) }
    path
  end

  def read(path)
    check_office_file(path) if ZIPPED.include?(@extension)

    case @extension
    when ".pdf" then read_pdf(path)
    when *TO_PDF then read_pdf(convert(path, "pdf"))
    when *SHEETS then read_sheets(path)
    when *TO_XLSX then read_sheets(convert(path, "xlsx"))
    when *TEXT then read_text(path)
    when *IMAGES then [[], [Visual.new("V1", path, ["the image"])]]
    when *TO_PNG then [[], [Visual.new("V1", convert(path, "png"), ["the image"])]]
    else raise Unreadable, "#{@extension.presence || 'This type of'} files can't be read. Upload a PDF, Word, PowerPoint, Excel or image file."
    end
  end

  # ── Office files ───────────────────────────────────────────────────────────

  def check_office_file(path)
    # A password-protected .docx or .xlsx is not a zip but an old-style container
    raise Unreadable, "The file is password-protected. Upload an unlocked copy." if File.binread(path, 4) == OLE_HEADER

    unpacked = Zip::File.open(path) { |zip| zip.entries.sum(&:size) }
    raise Unreadable, "The file is too large once opened. Upload a smaller copy." if unpacked > MAX_UNPACKED_BYTES
  rescue Zip::Error
    raise Unreadable, "The file is damaged. Upload a fresh copy."
  end

  # LibreOffice, with the app's own time limit and per-thread profile (DocumentGeneratorBase)
  def convert(path, format)
    out_dir = File.join(@dir, "converted")
    FileUtils.mkdir_p(out_dir)
    command = ["soffice", "--headless", "-env:UserInstallation=file://#{DocumentGeneratorBase.libreoffice_profile_dir}",
               "--convert-to", format, "--outdir", out_dir, path]
    DocumentGeneratorBase.run_libreoffice(command, label: "a KPI report document")

    converted = File.join(out_dir, "document.#{format}")
    return converted if File.exist?(converted)

    raise Unreadable, "The file could not be opened. It may be damaged or password-protected."
  rescue DocumentGeneratorBase::LibreofficeTimeout
    raise Unreadable, "The file took too long to open. Upload it as a PDF."
  end

  # ── PDF ────────────────────────────────────────────────────────────────────

  def read_pdf(path)
    reader = PDF::Reader.new(path)
    @skipped << "pages after #{MAX_PAGES}" if reader.page_count > MAX_PAGES

    # Step 1: the text of each page. A page whose text can't be taken out counts as empty, so it is looked at
    pages = reader.pages.first(MAX_PAGES)
    texts = pages.map { |page| page_text(page) }
    # Step 2: the pages to look at
    pictures = pages_with_pictures(pages)
    look_at = texts.each_index.select { |i| texts[i].strip.length < SPARSE_PAGE_CHARS || pictures.include?(i) }
    @skipped << "scans and pictures after page #{look_at[MAX_VISUAL_PAGES - 1] + 1}" if look_at.size > MAX_VISUAL_PAGES
    look_at = look_at.first(MAX_VISUAL_PAGES)

    parts = texts.each_with_index.filter_map { |text, i| Part.new("P#{i + 1}", "page #{i + 1}", text) if text.present? }
    visuals = look_at.any? ? [Visual.new("V1", pages_only(path, look_at), look_at.map { |i| "page #{i + 1}" })] : []
    [cap(parts), visuals]
  rescue PDF::Reader::EncryptedPDFError, HexaPDF::EncryptionError
    raise Unreadable, "The file is password-protected. Upload an unlocked copy."
  rescue PDF::Reader::MalformedPDFError, PDF::Reader::UnsupportedFeatureError, HexaPDF::Error
    raise Unreadable, "The file is damaged. Upload a fresh copy."
  end

  def page_text(page)
    page.text.to_s
  rescue PDF::Reader::EncryptedPDFError
    raise
  rescue StandardError
    ""
  end

  # The indexes of the pages that hold a large picture of their own
  def pages_with_pictures(pages)
    found = pages.map { |page| large_pictures(page) }
    repeats = found.flat_map(&:uniq).tally
    found.each_index.select { |i| found[i].any? { |picture| repeats[picture] <= MAX_PICTURE_REPEATS } }.to_set
  end

  # Each large picture on a page, told apart by its size
  def large_pictures(page)
    page.xobjects.values.filter_map do |object|
      width, height, length = object.hash.values_at(:Width, :Height, :Length)
      [width, height, length] if object.hash[:Subtype] == :Image && width.to_i * height.to_i >= LARGE_PICTURE_PIXELS
    end
  rescue StandardError
    []
  end

  # A PDF of only these pages, so the AI is not sent (and the firm not charged for) the rest
  def pages_only(path, indexes)
    source = HexaPDF::Document.open(path)
    target = HexaPDF::Document.new
    indexes.each { |i| target.pages << target.import(source.pages[i]) }
    out = File.join(@dir, "pages.pdf")
    target.write(out)
    out
  end

  # ── Excel, text ────────────────────────────────────────────────────

  def read_sheets(path)
    # Without the option, a cell with some words in bold comes back as HTML, and quotes from it don't match
    book = Roo::Excelx.new(path, disable_html_wrapper: true)
    @skipped << "sheets after the first #{MAX_SHEETS}" if book.sheets.size > MAX_SHEETS

    parts = book.sheets.first(MAX_SHEETS).each_with_index.filter_map do |name, index|
      cells, lines = sheet_rows(book, name)
      Part.new("S#{index + 1}", "sheet #{name}", lines.join("\n"), cells) if lines.any?
    end
    extra_parts, visuals = around_the_cells(path)
    [cap(parts + extra_parts), visuals]
  rescue Unreadable
    raise
  rescue StandardError => e
    # Roo raises many kinds of error for a workbook it can't follow
    Rails.logger.warn("[KpiDocumentReader] document #{@document.id}: #{e.class}")
    raise Unreadable, "The spreadsheet could not be opened. Save it again as .xlsx and upload that."
  end

  # A sheet's cells by position, and its rows as "B14: text | C14: text"
  def sheet_rows(book, name)
    cells = {}
    lines = []
    book.each_row_streaming(sheet: name, pad_cells: false) do |row|
      if lines.size >= MAX_ROWS
        @skipped << "rows after #{MAX_ROWS} in sheet #{name}"
        break
      end

      filled = row.compact.filter_map do |cell|
        # The stored value, not the displayed one: a cell showing "12" may hold 12.5
        value = cell.value.to_s.strip
        next if value.empty?

        line, column = cell.coordinate.to_a
        position = "#{Roo::Utils.number_to_letter(column)}#{line}"
        cells[position] = value
        "#{position}: #{value}"
      end
      lines << filled.join(" | ") if filled.any?
    end
    [cells, lines]
  end

  # What a workbook holds outside its cells, taken from the .xlsx itself (a zip): the words of cell comments and text
  # boxes as parts, and its pictures to look at
  def around_the_cells(path)
    Zip::File.open(path) do |zip|
      parts = { "C1" => ["cell comments", %r{\Axl/(threadedComments/|comments)}], "D1" => ["text boxes", %r{\Axl/drawings/drawing}] }
              .filter_map do |ref, (label, wanted)|
        text = zip.entries.select { |entry| entry.name.match?(wanted) && entry.name.end_with?(".xml") }.map { |entry| words_in(entry) }.compact_blank.join("\n")
        Part.new(ref, label, text) if text.present?
      end
      [parts, sheet_pictures(zip)]
    end
  end

  # No network and no entities: the file comes from outside. A threaded comment's words are in <text>, the others' in <t>
  def words_in(entry)
    Nokogiri::XML(entry.get_input_stream.read, &:nonet).xpath("//*[local-name()='t' or local-name()='text'][not(*)]").map(&:text).join(" ")
  end

  def sheet_pictures(zip)
    pictures = zip.entries.select { |entry| entry.name.match?(%r{\Axl/media/.+\.(png|jpe?g)\z}i) }
    @skipped << "pictures after the first #{MAX_SHEET_PICTURES}" if pictures.size > MAX_SHEET_PICTURES

    pictures.first(MAX_SHEET_PICTURES).each_with_index.map do |entry, index|
      out = File.join(@dir, "picture#{index + 1}#{File.extname(entry.name).downcase}")
      File.binwrite(out, entry.get_input_stream.read)
      Visual.new("V#{index + 1}", out, ["picture #{index + 1} in the workbook"])
    end
  end

  def read_text(path)
    text = decode(File.binread(path))
    [cap(text.present? ? [Part.new("P1", "the text", text)] : []), []]
  end

  # Excel saves CSV files in the computer's own encoding, not always UTF-8
  def decode(bytes)
    # Step 1: a mark at the start says which it is
    return bytes.force_encoding("UTF-16").encode("UTF-8", invalid: :replace, undef: :replace) if bytes.start_with?("\xFF\xFE".b, "\xFE\xFF".b)

    text = bytes.dup.force_encoding("UTF-8").delete_prefix("\uFEFF")
    return text if text.valid_encoding?

    # Step 2: Japanese, when reading it so gives kana; else Western European
    japanese = bytes.dup.force_encoding("Windows-31J")
    japanese = japanese.valid_encoding? ? japanese.encode("UTF-8", undef: :replace) : ""
    japanese.match?(/[ぁ-んァ-ヶ]/) ? japanese : bytes.force_encoding("Windows-1252").encode("UTF-8", undef: :replace)
  end

  # The whole text is limited; what is left out is named
  def cap(parts)
    budget = MAX_CHARS
    kept = parts.take_while { |part| (budget -= part.text.length) >= 0 }
    return kept if kept.size == parts.size

    # A first part over the limit on its own is cut, so a huge sheet still gives something
    if kept.empty?
      first = parts.first
      kept = [Part.new(first.ref, first.label, first.text.first(MAX_CHARS), first.cells)]
      @skipped << "the end of #{first.label}"
    end
    @skipped << "everything after #{kept.last.label}" if parts.size > kept.size
    kept
  end
end
