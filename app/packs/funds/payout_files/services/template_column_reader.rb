# frozen_string_literal: true

# ① Reads a bank template's column names from its header row, reading no more than the first 20 rows.
# xlsx through rubyXL, csv through CSV. Duplicate names get their column letter (E13).
# openspec/changes/distribution-payout-files/design.md (card ① "Build notes", D7)
# Worked examples H5, E11–E14, E16, X9–X11 — openspec/changes/distribution-payout-files/business-rules.md
module TemplateColumnReader
  class Unreadable < StandardError; end

  MAX_ROWS = 20
  MAX_BYTES = 2 * 1024 * 1024
  EXTENSIONS = %w[xlsx csv].freeze
  WRONG_FILE = "Upload the bank's .xlsx or .csv template (up to 2 MB)"
  # rubyXL reads a whole workbook into memory: a 2 MB xlsx can unpack to far more (a zip bomb, or a sheet of sample
  # rows), so anything that unpacks past this is refused before it is parsed (review finding: memory)
  MAX_UNPACKED = 10 * 1024 * 1024
  TOO_BIG = "The template is too large to read — upload the bank's sample with only its header rows"

  module_function

  # → { columns: [{ index:, letter:, name: }], preamble_rows: n }
  def call(io:, ext:, header_row:)
    row_no = header_row.to_i
    raise Unreadable, "Header row must be between 1 and #{MAX_ROWS}" unless row_no.between?(1, MAX_ROWS)

    names = ext.to_s == "csv" ? csv_row(io, row_no) : xlsx_row(io, row_no)
    cells = names.each_with_index.filter_map do |name, index|
      text = name.to_s.strip
      { index:, letter: column_letter(index), name: text } if text.present?
    end
    # X11 — one name (or none) is a title line, not a header row; E14 — two names are enough
    raise Unreadable, "Row #{row_no} doesn't look like a header row — choose the row with the column names" if cells.size < 2

    # E13 — the same name twice: say which column each is
    counts = cells.pluck(:name).tally
    cells.each { |cell| cell[:name] = "#{cell[:name]} (column #{cell[:letter]})" if counts[cell[:name]] > 1 }
    { columns: cells, preamble_rows: row_no - 1 }
  end

  # X9, X10, E16 — the file's own checks, before reading it
  def check_file!(filename:, size:)
    ext = File.extname(filename.to_s).delete(".").downcase
    raise Unreadable, WRONG_FILE unless EXTENSIONS.include?(ext) && size.to_i.between?(1, MAX_BYTES)

    ext
  end

  def xlsx_row(io, row_no)
    sheet = parse_xlsx(io.read)[0]
    row = sheet && sheet[row_no - 1]
    row ? row.cells.map { |cell| cell&.value } : []
  end

  # The workbook, once its unpacked size is known to be safe. Used by the reader and by BankTemplateWriter.
  def parse_xlsx(bytes)
    # (open_buffer's block form returns the buffer, not the block's value)
    unpacked = Zip::File.open_buffer(StringIO.new(bytes)).entries.sum(&:size)
    raise Unreadable, TOO_BIG if unpacked > MAX_UNPACKED

    RubyXL::Parser.parse_buffer(bytes)
  rescue Unreadable
    raise
  rescue StandardError => e
    raise Unreadable, "The template can't be read (#{e.class.name.demodulize}) — upload the bank's .xlsx or .csv file again"
  end

  def csv_row(io, row_no)
    found = []
    text = io.read.to_s.force_encoding("UTF-8").delete_prefix("\uFEFF")
    CSV.new(text, row_sep: csv_row_sep(text)).each.with_index(1) do |row, number|
      (found = row) && break if number == row_no
      break if number >= MAX_ROWS
    end
    found
  rescue CSV::MalformedCSVError => e
    raise Unreadable, "The template can't be read (#{e.message.first(60)}) — upload the bank's .xlsx or .csv file again"
  end

  # The template's line ending: CRLF if it has any. CSV's own guess takes the first line break it meets, which may be
  # inside a quoted cell.
  def csv_row_sep(text)
    text.include?("\r\n") ? "\r\n" : "\n"
  end

  # 0 → A, 25 → Z, 26 → AA
  def column_letter(index)
    letters = +""
    index += 1
    while index.positive?
      index, rem = (index - 1).divmod(26)
      letters.prepend((65 + rem).chr)
    end
    letters
  end
end
