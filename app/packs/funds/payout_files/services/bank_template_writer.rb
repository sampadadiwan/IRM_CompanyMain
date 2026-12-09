# frozen_string_literal: true

# delete_row, set_number_format (as XlsxToTemplate loads them)
require "rubyXL/convenience_methods"

# ⑤ Fills the bank's own bulk-payment template: everything down to the header row is kept as the bank made it (rows,
# styles, the preamble above), every row below it is replaced by one row per ready payment, each mapped column filled
# from PayoutSources. No database: the stored template and the rows in, bytes out.
# openspec/changes/distribution-payout-files/design.md (card ⑤ "BankTemplateWriter", D7)
# Worked examples H15, H16, E54–E61, X24 — openspec/changes/distribution-payout-files/business-rules.md § 5
class BankTemplateWriter
  class Unreadable < StandardError; end

  UNREADABLE = "the stored bank template can't be read — upload it again"
  CONTENT_TYPES = { "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "csv" => "text/csv" }.freeze

  # template_bytes: the template's content when the caller has it; otherwise the stored template is read
  def write(rows:, format:, effective_date:, batch_number:, distribution:, now: nil, template_bytes: nil)
    ext = format.template_extension
    bytes = template_bytes || read_template(format)
    context = { effective_date:, distribution: }
    mappings = Array(format.column_mappings)
    body = ext == "csv" ? write_csv(bytes, format.header_row.to_i, rows, mappings, context) : write_xlsx(bytes, format.header_row.to_i, rows, mappings, context)
    { bytes: body, file_name: PayoutFileWriter.file_name(distribution, batch_number, ext), content_type: CONTENT_TYPES.fetch(ext) }
  end

  private

  # X24 — a missing or broken stored template
  def read_template(format)
    raise Unreadable, UNREADABLE unless format.template

    format.template.open(&:read)
  rescue Unreadable
    raise
  rescue StandardError
    raise Unreadable, UNREADABLE
  end

  # E54, E60 — rows above and at the header row are the bank's, with their styles; the rest is ours.
  # Only parsing the template can say "can't be read"; any other error is ours and goes up as one (developers told).
  def write_xlsx(bytes, header_row, rows, mappings, context)
    workbook = TemplateColumnReader.parse_xlsx(bytes)
    sheet = workbook[0] || raise(Unreadable, UNREADABLE)
    # Bank sample rows below the header go (from the bottom, so indexes don't move)
    (sheet.sheet_data.rows.size - 1).downto(header_row) { |index| sheet.delete_row(index) }
    rows.each_with_index do |row, offset|
      row_index = header_row + offset
      mappings.each do |mapping|
        value = PayoutSources.value(mapping, row, context)
        next if value.nil?

        column = mapping["index"].to_i
        if value.is_a?(BigDecimal)
          # E59 — amounts are numbers with two decimals: no currency symbol, no separators
          cell = sheet.add_cell(row_index, column, value.round(2).to_f)
          cell.set_number_format("0.00")
        else
          # E58 — a text cell is never run as a formula, so the value goes in exactly as it is ("+Plus Holdings")
          sheet.add_cell(row_index, column, value.to_s)
        end
      end
    end
    workbook.stream.string
  rescue TemplateColumnReader::Unreadable
    raise Unreadable, UNREADABLE
  end

  # H16, E54 — the template's records up to the header row are copied byte for byte (a quoted cell may span lines,
  # so they are counted as CSV records, as TemplateColumnReader counts them); then one line per payment, ending the
  # way the template's lines end (CRLF stays CRLF)
  def write_csv(bytes, header_row, rows, mappings, context)
    text = bytes.to_s.dup.force_encoding("UTF-8")
    row_sep = TemplateColumnReader.csv_row_sep(text)
    csv = CSV.new(text, row_sep:)
    kept = +""
    header = nil
    header_row.times do
      header = csv.shift || raise(Unreadable, UNREADABLE)
      kept << csv.line
    end
    kept << row_sep unless kept.end_with?("\n")
    # As wide as the bank's header row, so unmapped columns stay as empty cells (E55)
    width = [header.size, mappings.map { |mapping| mapping["index"].to_i + 1 }.max.to_i].max
    body = rows.map do |row|
      cells = Array.new(width)
      mappings.each do |mapping|
        value = PayoutSources.value(mapping, row, context)
        # E58 — a CSV opened in a spreadsheet would run "=…" as a formula, so such text gets a leading '
        cells[mapping["index"].to_i] = value.is_a?(BigDecimal) ? format("%.2f", value) : PayoutSources.escape_formula(value&.to_s)
      end
      CSV.generate_line(cells, row_sep:)
    end
    kept + body.join
  rescue CSV::MalformedCSVError
    raise Unreadable, UNREADABLE
  end
end
